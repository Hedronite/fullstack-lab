#!/bin/sh
# Lab 45 (trainpub: a nightly promotion gate that runs once, on time, keeps its failed runs, and
# leaves an audit snapshot behind) checker, POSIX sh. Run it from a starter/ or reference/ tree
# (scripts/ci_gate.py copies it next to the manifests and runs `sh check.sh`).
# Static only: it parses cronjob.yaml, hpa.yaml and snapshot.yaml with Nushell (`from yaml`)
# and never calls kubectl or a cluster. It never writes into the tree: the Nushell script goes into a
# mktemp dir removed by a trap, and nu runs through `env -i` with only PATH, LANG and a throwaway HOME.
# Prints one `Task n:` line per failed check, then `RESULT 45-trainpub-promotion-gate-cronjob fix PASS|FAIL`.
# Exit 0 PASS, 1 FAIL, 3 setup problem (no nu, a missing or unparseable file): no RESULT line.
set -u
lab=45-trainpub-promotion-gate-cronjob
src=$(pwd)
command -v nu >/dev/null || { echo "check.sh: nu (Nushell) not on PATH" >&2; exit 3; }
for f in cronjob.yaml hpa.yaml snapshot.yaml; do
  [ -f "$src/$f" ] || { echo "check.sh: $f missing in $src" >&2; exit 3; }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
mkdir -p "$work/home" || exit 3
cat > "$work/check.nu" <<'HEDRONITE_NU_EOF'
# Hedronite lab 45 checker (Nushell). Reads the three manifests from the current directory.
# snapshot.yaml holds two documents (VolumeSnapshotClass, VolumeSnapshot); split on `---` lines.
def docs [f: string] {
  let txt = (open --raw $f)
  let parts = ($txt | split row --regex '(?m)^---[ \t]*$' | where {|d| ($d | str trim | is-not-empty) })
  $parts | each {|d| $d | from yaml }
}
let cj = (open --raw cronjob.yaml | from yaml)
let hpa = (open --raw hpa.yaml | from yaml)
let snaps = (docs snapshot.yaml)

let cs = ($cj.spec? | default {})
let js = ($cs.jobTemplate?.spec? | default {})
let pod = ($js.template?.spec? | default {})

# Task 1: runs never overlap and a missed run may start at most two hours late.
let conc = ($cs.concurrencyPolicy? | default "Allow" | into string)
let suspended = ($cs.suspend? | default false)
let sdl = ($cs.startingDeadlineSeconds? | default null)
let sdl_ok = (try { $sdl != null and (($sdl | into int) >= 600) and (($sdl | into int) <= 7200) } catch { false })

# Task 2: failed gate runs stay readable.
let fhl = ($cs.failedJobsHistoryLimit? | default 1 | into int)

# Task 3: the Pod template still runs one gate per Job Pod start policy.
let rp = ($pod.restartPolicy? | default "" | into string)

# Task 4: the HPA scales the serving Deployment on CPU, so it keeps at least one replica.
let minr = ($hpa.spec?.minReplicas? | default 1 | into int)
let maxr = ($hpa.spec?.maxReplicas? | default 0 | into int)
let metrics = ($hpa.spec?.metrics? | default [])
let cpu_only_resource = (($metrics | length) > 0 and ($metrics | all {|m| ($m.type? | default "") == "Resource" }))
let tgt = ($hpa.spec?.scaleTargetRef?.name? | default "")
let min_ok = (if $cpu_only_resource { $minr >= 1 } else { $minr >= 0 })

# Task 5: the pre-gate snapshot survives deletion of the VolumeSnapshot object.
let vsc = ($snaps | where {|d| ($d.kind? | default "") == "VolumeSnapshotClass" and ($d.metadata?.name? | default "") == "model-store-snap" } | get -o 0 | default {})
let vs = ($snaps | where {|d| ($d.kind? | default "") == "VolumeSnapshot" and ($d.metadata?.name? | default "") == "model-store-before-gate" } | get -o 0 | default {})
let dp = ($vsc.deletionPolicy? | default "" | into string)
let vs_ok = (($vs.spec?.volumeSnapshotClassName? | default "") == "model-store-snap" and ($vs.spec?.source?.persistentVolumeClaimName? | default "") == "model-store")

let checks = [
  {ok: (($cj.kind? | default "") == "CronJob" and $conc == "Forbid" and not $suspended and $sdl_ok)
   msg: "Task 1: the CronJob trainpub-gate must set concurrencyPolicy: Forbid (Allow lets a slow gate overlap the next one, and both would move the same current pointer) and startingDeadlineSeconds between 600 and 7200 (a missed nightly run must not start more than two hours late; below 10 seconds the CronJob may not be scheduled), and must not be suspended."}
  {ok: ($fhl >= 1)
   msg: "Task 2: the CronJob must keep at least one failed Job (failedJobsHistoryLimit 1 or more); with 0, a failed gate run and its Pod logs are deleted and nobody can read why the gate did not decide."}
  {ok: ($rp == "Never" or $rp == "OnFailure")
   msg: "Task 3: the gate Pod template must set restartPolicy Never or OnFailure; a Job Pod may not use Always."}
  {ok: ($min_ok and $maxr >= $minr and $maxr >= 2 and $tgt == "edgeserve")
   msg: "Task 4: the HorizontalPodAutoscaler edgeserve scales on CPU (a resource metric), so minReplicas must be at least 1 (scaling to zero needs an object or external metric, and the API server rejects minReplicas: 0 otherwise); maxReplicas must be at least minReplicas and at least 2, and scaleTargetRef must name the Deployment edgeserve."}
  {ok: ($dp == "Retain" and $vs_ok)
   msg: "Task 5: the VolumeSnapshotClass model-store-snap must set deletionPolicy: Retain, so the snapshot taken before the gate stays for audit after the VolumeSnapshot object is deleted (Delete removes the underlying snapshot with it); the VolumeSnapshot model-store-before-gate must use that class and the claim model-store."}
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
