#!/bin/sh
# Lab 38 (trainpub: a training Job that refuses bad data) checker, POSIX sh. Run it from a starter/
# or reference/ tree (scripts/ci_gate.py copies it next to the manifests and runs `sh check.sh`).
# Static only: it parses job.yaml and storage.yaml with Nushell (`from yaml`) and never calls
# kubectl or a cluster. It never writes into the tree: the Nushell script goes into a mktemp dir
# removed by a trap, and nu runs through `env -i` with only PATH, LANG and a throwaway HOME.
# Prints one `Task n:` line per failed check, then `RESULT 38-trainpub-data-gate-job fix PASS|FAIL`.
# Exit 0 PASS, 1 FAIL, 3 setup problem (no nu, a missing or unparseable file): no RESULT line.
set -u
lab=38-trainpub-data-gate-job
src=$(pwd)
command -v nu >/dev/null || { echo "check.sh: nu (Nushell) not on PATH" >&2; exit 3; }
for f in job.yaml storage.yaml; do
  [ -f "$src/$f" ] || { echo "check.sh: $f missing in $src" >&2; exit 3; }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
mkdir -p "$work/home" || exit 3
cat > "$work/check.nu" <<'HEDRONITE_NU_EOF'
# Hedronite lab 38 checker (Nushell). Reads the two manifests from the current directory.
let j = (open --raw job.yaml | from yaml)
let raw = (open --raw storage.yaml | from yaml)
let docs = (if (($raw | describe) | str starts-with "record") { [$raw] } else { $raw })

let spec = ($j.spec? | default {})
let pod = ($spec.template?.spec? | default {})
let c = ($pod.containers? | default [] | where {|x| ($x.name? | default "") == "trainpub" } | get -o 0 | default {})
let rules = ($spec.podFailurePolicy?.rules? | default [])

let fail65 = ($rules | any {|r|
  ($r.action? | default "") == "FailJob" and ($r.onExitCodes?.operator? | default "") == "In" and (($r.onExitCodes?.containerName? | default "trainpub") == "trainpub") and ($r.onExitCodes?.values? | default [] | any {|v| ($v | into string) == "65" })
})
let never = (($pod.restartPolicy? | default "") == "Never")
let ignore_disruption = ($rules | any {|r|
  ($r.action? | default "") == "Ignore" and ($r.onPodConditions? | default [] | any {|p| ($p.type? | default "") == "DisruptionTarget" })
})

let backoff = ($spec.backoffLimit? | default 6)
let deadline = ($spec.activeDeadlineSeconds? | default 0)
let ttl = ($spec.ttlSecondsAfterFinished? | default (-1))
let one = ((($spec.completions? | default 1) == 1) and (($spec.parallelism? | default 1) == 1))

let mounts = ($c.volumeMounts? | default [])
let bmount = ($mounts | where {|m| ($m.name? | default "") == "batches" } | get -o 0 | default {})
let mmount = ($mounts | where {|m| ($m.name? | default "") == "models" } | get -o 0 | default {})
let batches_ro = ((($bmount | columns | length) > 0) and (($bmount.readOnly? | default false) == true))
let models_rw = ((($mmount | columns | length) > 0) and (($mmount.readOnly? | default false) == false))

let sc = ($docs | where {|d| ($d.kind? | default "") == "StorageClass" } | get -o 0 | default {})
let pvc = ($docs | where {|d| ($d.kind? | default "") == "PersistentVolumeClaim" and ($d.metadata?.name? | default "") == "model-store" } | get -o 0 | default {})
let sc_ok = ((($sc.reclaimPolicy? | default "Delete") == "Retain") and (($sc.allowVolumeExpansion? | default false) == true))
let pvc_ok = ((($pvc.spec?.storageClassName? | default "") == ($sc.metadata?.name? | default "-")) and (($pvc.spec?.accessModes? | default []) == ["ReadWriteOncePod"]))

let req = ($c.resources?.requests? | default {})
let lim = ($c.resources?.limits? | default {})
let res_ok = ($req.cpu? != null and $req.memory? != null and $lim.memory? != null and (($lim.memory? | into string) == ($req.memory? | into string)))

let checks = [
  {ok: ($fail65 and $never)
   msg: "Task 1: a schema refusal (exit 65) must fail the Job at once: restartPolicy Never and a podFailurePolicy rule with action FailJob, onExitCodes operator In and value 65 for the trainpub container."}
  {ok: $ignore_disruption
   msg: "Task 1: a Pod lost to a disruption (node drain, preemption) must not use up the retry budget: add a podFailurePolicy rule with action Ignore on the DisruptionTarget condition."}
  {ok: ($backoff >= 1 and $backoff <= 4 and $deadline > 0 and $ttl >= 3600 and $one)
   msg: "Task 2: bound the Job: backoffLimit from 1 to 4, an activeDeadlineSeconds, ttlSecondsAfterFinished of 3600 or more (keep the refusal readable for a while), completions 1 and parallelism 1."}
  {ok: ($batches_ro and $models_rw)
   msg: "Task 3: the batches volume must be mounted readOnly: true (the job checks the batch and never changes it); the models volume stays writable."}
  {ok: $sc_ok
   msg: "Task 4: the model-store StorageClass must set reclaimPolicy: Retain (published versions outlive the claim) and allowVolumeExpansion: true."}
  {ok: $pvc_ok
   msg: "Task 4: the model-store claim must use that StorageClass and accessModes [ReadWriteOncePod], so only one Pod in the cluster can write published versions."}
  {ok: $res_ok
   msg: "Task 5: the trainpub container needs cpu and memory requests (the scheduler places Pods by requests) and a memory limit equal to its memory request."}
]
let failed = ($checks | where not ok | get msg)
$failed | each {|m| print $m } | ignore
if ($failed | is-empty) { exit 0 } else { exit 10 }
HEDRONITE_NU_EOF
env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" nu --no-config-file "$work/check.nu"
rc=$?
case $rc in
  0) echo "RESULT $lab fix PASS"; exit 0 ;;
  10) echo "RESULT $lab fix FAIL"; exit 1 ;;
  *) echo "check.sh: nu failed with rc=$rc (unparseable manifest?); no verdict" >&2; exit 3 ;;
esac
