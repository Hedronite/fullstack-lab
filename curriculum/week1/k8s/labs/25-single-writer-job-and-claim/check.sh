#!/bin/sh
# Lab 25 (single-writer training Job, claim and StorageClass) checker, POSIX sh. Run it from a starter/ or
# reference/ tree (scripts/ci_gate.py copies it next to the manifests and runs `sh check.sh`).
# Static only: it parses job.yaml, pvc.yaml and storageclass.yaml with Nushell (`from yaml`) and never
# calls kubectl or a cluster. It never writes into the tree: the Nushell script goes into a mktemp dir
# removed by a trap, and nu runs through `env -i` with only PATH, LANG and a throwaway HOME.
# Prints one `Task n:` line per failed check, then `RESULT 25-single-writer-job-and-claim fix PASS|FAIL`.
# Exit 0 PASS, 1 FAIL, 3 setup problem (no nu, a missing or unparseable file): no RESULT line.
set -u
lab=25-single-writer-job-and-claim
src=$(pwd)
command -v nu >/dev/null || { echo "check.sh: nu (Nushell) not on PATH" >&2; exit 3; }
for f in job.yaml pvc.yaml storageclass.yaml; do
  [ -f "$src/$f" ] || { echo "check.sh: $f missing in $src" >&2; exit 3; }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
mkdir -p "$work/home" || exit 3
cat > "$work/check.nu" <<'HEDRONITE_NU_EOF'
# Hedronite lab 25 checker (Nushell). Reads the three manifests from the current directory.
let j = (open --raw job.yaml | from yaml)
let p = (open --raw pvc.yaml | from yaml)
let sc = (open --raw storageclass.yaml | from yaml)

let spec = ($j.spec? | default {})
let pod = ($spec.template?.spec? | default {})
let c = ($pod.containers? | default [] | get -o 0 | default {})
let image = ($c.image? | default "")
let rules = ($spec.podFailurePolicy?.rules? | default [])
let par = ($spec.parallelism? | default 1)
let comp = ($spec.completions? | default 1)
let backoff = ($spec.backoffLimit? | default 6)
let deadline = ($spec.activeDeadlineSeconds? | default 0)
let ttl = ($spec.ttlSecondsAfterFinished? | default 0)

let fail_rule = ($rules | any {|r|
  let oe = ($r.onExitCodes? | default {})
  ($r.action? | default "") == "FailJob" and ($oe.containerName? | default "") == ($c.name? | default "-") and ($oe.operator? | default "") == "In" and (($oe.values? | default []) | any {|v| ($v | into string) == "78" })
})
let ignore_rule = ($rules | any {|r|
  ($r.action? | default "") == "Ignore" and (($r.onPodConditions? | default []) | any {|x| ($x.type? | default "") == "DisruptionTarget" })
})

let claim = ($pod.volumes? | default [] | where {|v| $v.persistentVolumeClaim? != null } | get -o 0 | default {})
let vol_name = ($claim.name? | default "-")
let claim_name = ($claim.persistentVolumeClaim?.claimName? | default "-")
let mounted = ($c.volumeMounts? | default [] | any {|m| $m.name? == $vol_name })
let modes = ($p.spec?.accessModes? | default [])
let env_ttl = ($c.env? | default [] | where {|e| $e.name? == "LEASE_TTL_SECS" } | get -o 0 | default {} | get -o value | default "0" | into string)
let ttl_ok = ($env_ttl =~ '^[0-9]+$' and (($env_ttl | into int) >= 30))
let req = ($c.resources?.requests? | default {})

let checks = [
  {ok: ($par == 1 and $comp == 1 and (($pod.restartPolicy? | default "Always") == "Never"))
   msg: "Task 1: one copy by design: parallelism 1, completions 1 and restartPolicy Never (a Pod failure policy needs Never, and a Job can still start the program twice, so the program takes a lease)."}
  {ok: ($backoff >= 1 and $backoff <= 6 and $deadline > 0 and $deadline <= 3600)
   msg: "Task 2: bound the retries: backoffLimit between 1 and 6, and activeDeadlineSeconds set to 3600 or less (the deadline takes precedence over backoffLimit)."}
  {ok: $fail_rule
   msg: "Task 3: podFailurePolicy needs a FailJob rule on exit code 78 for the trainer container (onExitCodes, operator In), because retrying a configuration error cannot help."}
  {ok: $ignore_rule
   msg: "Task 3: podFailurePolicy needs an Ignore rule for the DisruptionTarget Pod condition, so a node drain does not spend the retry budget."}
  {ok: ($ttl >= 1 and $ttl <= 86400)
   msg: "Task 4: set ttlSecondsAfterFinished between 1 and 86400 so the finished Job and its Pods are cleaned up."}
  {ok: (($modes | length) == 1 and ($modes | get 0) == "ReadWriteOncePod")
   msg: "Task 5: the claim must request exactly ReadWriteOncePod, so only one Pod in the cluster can mount it read-write (ReadWriteOnce only limits it to one node)."}
  {ok: ($claim_name == ($p.metadata?.name? | default "") and $mounted)
   msg: "Task 5: the Job must mount the claim: volumes[].persistentVolumeClaim.claimName equals the claim's name, and the container has a volumeMount for that volume."}
  {ok: (($sc.volumeBindingMode? | default "Immediate") == "WaitForFirstConsumer" and ($sc.allowVolumeExpansion? | default false) == true)
   msg: "Task 6: the StorageClass needs volumeBindingMode WaitForFirstConsumer and allowVolumeExpansion true."}
  {ok: (($sc.reclaimPolicy? | default "Delete") == "Retain" and ($p.spec?.storageClassName? | default "") == ($sc.metadata?.name? | default "-"))
   msg: "Task 6: the StorageClass reclaimPolicy must be Retain (checkpoints outlive the claim) and the claim's storageClassName must be that class."}
  {ok: $ttl_ok
   msg: "Task 7: the trainer needs env LEASE_TTL_SECS (a string of digits) of 30 or more, the time after which an un-renewed lease may be taken over."}
  {ok: ($req.cpu? != null and $req.memory? != null)
   msg: "Task 7: the trainer container needs resources.requests for cpu and memory."}
  {ok: (($image =~ ':[^:/]+$' and not ($image | str ends-with ':latest')) or ($image | str contains '@sha256:'))
   msg: "Task 7: the image is unpinned (no tag, or :latest), so a retry may not run the same program."}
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
