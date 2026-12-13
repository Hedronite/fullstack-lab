#!/bin/sh
# Lab 39 (held: a rollout that keeps the last good version serving) checker, POSIX sh. Run it from a
# starter/ or reference/ tree (scripts/ci_gate.py copies it next to the files and runs `sh check.sh`).
# Static only: it parses deployment.yaml with Nushell (`from yaml`) and reads pipeline.sh as text; it
# never calls kubectl or a cluster and never runs pipeline.sh. It never writes into the tree: the
# Nushell script goes into a mktemp dir removed by a trap, and nu runs through `env -i` with only
# PATH, LANG and a throwaway HOME.
# Prints one `Task n:` line per failed check, then `RESULT 39-held-rollout-last-good-serves fix PASS|FAIL`.
# Exit 0 PASS, 1 FAIL, 3 setup problem (no nu, a missing or unparseable file): no RESULT line.
set -u
lab=39-held-rollout-last-good-serves
src=$(pwd)
command -v nu >/dev/null || { echo "check.sh: nu (Nushell) not on PATH" >&2; exit 3; }
for f in deployment.yaml pipeline.sh; do
  [ -f "$src/$f" ] || { echo "check.sh: $f missing in $src" >&2; exit 3; }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
mkdir -p "$work/home" || exit 3
cat > "$work/check.nu" <<'HEDRONITE_NU_EOF'
# Hedronite lab 39 checker (Nushell). Reads deployment.yaml and pipeline.sh from the current directory.
let d = (open --raw deployment.yaml | from yaml)
let spec = ($d.spec? | default {})
let tmpl = ($spec.template? | default {})
let pod = ($tmpl.spec? | default {})
let c = ($pod.containers? | default [] | where {|x| ($x.name? | default "") == "held" } | get -o 0 | default {})

let strat = ($spec.strategy? | default {})
let ru = ($strat.rollingUpdate? | default {})
let rolling = ((($strat.type? | default "RollingUpdate") == "RollingUpdate") and (($ru.maxUnavailable? | default "25%" | into string) == "0") and ((($ru.maxSurge? | default "25%" | describe) == "int") and (($ru.maxSurge? | default 0) >= 1)))

let rp = ($c.readinessProbe? | default {})
let ready = ((($rp.httpGet?.path? | default "") == "/readyz") and ($rp.httpGet?.port? != null))

let pds = ($spec.progressDeadlineSeconds? | default 600)
let mrs = ($spec.minReadySeconds? | default 0)
let deadline_ok = (($spec.progressDeadlineSeconds? != null) and ($pds >= 60) and ($pds <= 900) and ($pds > $mrs))

let rhl = ($spec.revisionHistoryLimit? | default 10)
let history_ok = (($spec.revisionHistoryLimit? != null) and ($rhl >= 2))

let image = ($c.image? | default "")
let tag = (if ($image | str contains ":") { $image | split row ":" | last } else { "" })
let vlabel = ($tmpl.metadata?.labels?.version? | default "" | into string)
let sel = ($spec.selector?.matchLabels? | default {})
let version_ok = (($tag != "") and ($vlabel == $tag) and not ("version" in ($sel | columns)) and (($sel.app? | default "") == "held"))

let lines = (open --raw pipeline.sh | lines | where {|l| ($l | str trim | str starts-with "#") == false })
let gate = ($lines | where {|l| $l | str contains "kubectl rollout status deployment/held" })
let gate_ok = ($gate | any {|l|
  ($l | str contains "--timeout=") and ($l | str contains "|| {") and ($l | str contains "kubectl rollout undo deployment/held") and ($l | str contains "exit 1") and not ($l | str contains "|| true")
})

let checks = [
  {ok: $rolling
   msg: "Task 1: keep the last good version serving during an update: strategy RollingUpdate with maxUnavailable: 0 and a whole-number maxSurge of 1 or more (Recreate stops every old Pod before a new one is ready)."}
  {ok: $ready
   msg: "Task 2: the held container needs a readinessProbe (httpGet on /readyz with a port), so a new Pod that cannot serve is never counted available and the rollout stops instead of replacing v1."}
  {ok: $deadline_ok
   msg: "Task 3: set progressDeadlineSeconds between 60 and 900 and above minReadySeconds, so a stuck rollout is reported (Progressing False, ProgressDeadlineExceeded) within minutes, not after a day."}
  {ok: $history_ok
   msg: "Task 4: set revisionHistoryLimit to 2 or more; with 0 the old ReplicaSets are cleaned up and the rollout cannot be undone."}
  {ok: $version_ok
   msg: "Task 5: the Pod template label version must equal the image tag (the status card names the serving version from it), and the selector must match on app: held only, not on version."}
  {ok: $gate_ok
   msg: "Task 6: pipeline.sh must run kubectl rollout status deployment/held with a --timeout and, when it fails, run kubectl rollout undo deployment/held and exit 1; never swallow the failure with || true."}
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
  *) echo "check.sh: nu failed with rc=$rc (unparseable file?); no verdict" >&2; exit 3 ;;
esac
