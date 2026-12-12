#!/bin/sh
# Lab 37 (edgeserve: gate before ready) checker, POSIX sh. Run it from a starter/ or reference/
# tree (scripts/ci_gate.py copies it next to the manifests and runs `sh check.sh`).
# Static only: it parses deployment.yaml and service.yaml with Nushell (`from yaml`) and never
# calls kubectl or a cluster. It never writes into the tree: the Nushell script goes into a
# mktemp dir removed by a trap, and nu runs through `env -i` with only PATH, LANG and a throwaway HOME.
# Prints one `Task n:` line per failed check, then `RESULT 37-edgeserve-gate-before-ready fix PASS|FAIL`.
# Exit 0 PASS, 1 FAIL, 3 setup problem (no nu, a missing or unparseable file): no RESULT line.
set -u
lab=37-edgeserve-gate-before-ready
src=$(pwd)
command -v nu >/dev/null || { echo "check.sh: nu (Nushell) not on PATH" >&2; exit 3; }
for f in deployment.yaml service.yaml; do
  [ -f "$src/$f" ] || { echo "check.sh: $f missing in $src" >&2; exit 3; }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
mkdir -p "$work/home" || exit 3
cat > "$work/check.nu" <<'HEDRONITE_NU_EOF'
# Hedronite lab 37 checker (Nushell). Reads the two manifests from the current directory.
let d = (open --raw deployment.yaml | from yaml)
let s = (open --raw service.yaml | from yaml)

let tpl = ($d.spec?.template? | default {})
let labels = ($tpl.metadata?.labels? | default {})
let pod = ($tpl.spec? | default {})
let c = ($pod.containers? | default [] | where {|x| ($x.name? | default "") == "api" } | get -o 0 | default {})
let inits = ($pod.initContainers? | default [])
let gate = ($inits | where {|x| ($x.name? | default "") == "verify-models" } | get -o 0 | default {})
let has_gate = (($gate | columns | length) > 0)
let gate_regular = ($has_gate and (($gate.restartPolicy? | default "") != "Always") and $gate.readinessProbe? == null and $gate.livenessProbe? == null and $gate.startupProbe? == null and (($gate.command? | default [] | length) > 0))
let ro_mount = ($c.volumeMounts? | default [] | any {|m| ($m.name? | default "") == "models" and ($m.readOnly? | default false) == true })

let sp = ($c.startupProbe? | default {})
let sp_budget = (($sp.failureThreshold? | default 3) * ($sp.periodSeconds? | default 10))
let sp_ok = (($sp | columns | length) > 0 and ($sp.httpGet?.path? | default "") == "/healthz" and $sp_budget >= 120)
let live_path = ($c.livenessProbe?.httpGet?.path? | default "")
let ready_path = ($c.readinessProbe?.httpGet?.path? | default "")

let ru = ($d.spec?.strategy?.rollingUpdate? | default {})
let max_unavail = ($ru.maxUnavailable? | default "25%" | into string)
let max_surge = ($ru.maxSurge? | default "25%" | into string)
let mrs = ($d.spec?.minReadySeconds? | default 0)
let port_names = ($c.ports? | default [] | each {|p| $p.name? | default "" })

let pnra = ($s.spec?.publishNotReadyAddresses? | default false)
let sel = ($s.spec?.selector? | default {})
let sel_ok = (($sel | columns | length) > 0 and ($sel | columns | all {|k| ($labels | get -o $k) == ($sel | get $k) }))
let tp = ($s.spec?.ports? | default [] | get -o 0 | default {} | get -o targetPort)
let tp_ok = (($tp | describe) == "string" and ($port_names | any {|n| $n == $tp }))

let checks = [
  {ok: $gate_regular
   msg: "Task 1: verify-models must be a regular init container (no restartPolicy: Always, no probes, a command), so the server cannot start before the model files are copied and their checksums pass."}
  {ok: $ro_mount
   msg: "Task 1: the api container must mount the models volume with readOnly: true; a model file is checked once, before the server starts, and the server must not change it."}
  {ok: $sp_ok
   msg: "Task 2: the api container needs a startupProbe on /healthz with failureThreshold x periodSeconds of 120 or more, so a slow model load is not killed by the liveness probe."}
  {ok: ($live_path == "/healthz")
   msg: "Task 3: the livenessProbe must ask /healthz (alive), not /readyz; when no model version passes the gate /readyz answers 503 and a liveness probe there restarts the container in a loop."}
  {ok: ($ready_path == "/readyz")
   msg: "Task 3: the readinessProbe must ask /readyz, which answers 200 only while a version that passed the gate is serving."}
  {ok: ($mrs >= 30 and ($max_unavail in ["0" "0%"]) and not ($max_surge in ["0" "0%"]))
   msg: "Task 4: the rollout must count a new Pod as available only after it stayed ready for minReadySeconds of 30 or more, with maxUnavailable 0 and a maxSurge above 0."}
  {ok: ($pnra == false)
   msg: "Task 5: the Service must not set publishNotReadyAddresses: true; with it, endpoints ignore readiness and not-ready Pods get traffic."}
  {ok: ($sel_ok and $tp_ok)
   msg: "Task 5: the Service selector must match the Pod template labels and targetPort must be the container port name (http)."}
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
