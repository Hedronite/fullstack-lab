#!/bin/sh
# Lab 44 (edgeserve: a live reload that reaches the running Pods) checker, POSIX sh. Run it from a
# starter/ or reference/ tree (scripts/ci_gate.py copies it next to the manifests and runs `sh check.sh`).
# Static only: it parses configmap.yaml, deployment.yaml and service.yaml with Nushell (`from yaml`)
# and never calls kubectl or a cluster. It never writes into the tree: the Nushell script goes into a
# mktemp dir removed by a trap, and nu runs through `env -i` with only PATH, LANG and a throwaway HOME.
# Prints one `Task n:` line per failed check, then `RESULT 44-edgeserve-live-reload fix PASS|FAIL`.
# Exit 0 PASS, 1 FAIL, 3 setup problem (no nu, a missing or unparseable file): no RESULT line.
set -u
lab=44-edgeserve-live-reload
src=$(pwd)
command -v nu >/dev/null || { echo "check.sh: nu (Nushell) not on PATH" >&2; exit 3; }
for f in configmap.yaml deployment.yaml service.yaml; do
  [ -f "$src/$f" ] || { echo "check.sh: $f missing in $src" >&2; exit 3; }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
mkdir -p "$work/home" || exit 3
cat > "$work/check.nu" <<'HEDRONITE_NU_EOF'
# Hedronite lab 44 checker (Nushell). Reads the three manifests from the current directory.
let cm = (open --raw configmap.yaml | from yaml)
let d = (open --raw deployment.yaml | from yaml)
let s = (open --raw service.yaml | from yaml)

let spec = ($d.spec? | default {})
let tpl = ($spec.template? | default {})
let labels = ($tpl.metadata?.labels? | default {})
let pod = ($tpl.spec? | default {})
let c = ($pod.containers? | default [] | where {|x| ($x.name? | default "") == "api" } | get -o 0 | default {})

# Task 1: the reload policy ConfigMap reaches the running container.
let cm_name = ($cm.metadata?.name? | default "")
let cm_ok = (($cm.kind? | default "") == "ConfigMap" and $cm_name == "edgeserve-reload-policy" and ("policy.yaml" in (($cm.data? | default {}) | columns)) and ($cm.immutable? | default false) == false)
let pol_vols = ($pod.volumes? | default [] | where {|v| ($v.configMap?.name? | default "") == "edgeserve-reload-policy" } | each {|v| $v.name? | default "" })
let pol_mounts = ($c.volumeMounts? | default [] | where {|m| ($m.name? | default "") in $pol_vols })
let mount_ok = ($pol_mounts | any {|m| $m.subPath? == null and $m.subPathExpr? == null and ($m.readOnly? | default false) == true and (($m.mountPath? | default "") | str starts-with "/") })
let env_from_policy = (($c.env? | default [] | any {|e| ($e.valueFrom?.configMapKeyRef?.name? | default "") == "edgeserve-reload-policy" }) or ($c.envFrom? | default [] | any {|e| ($e.configMapRef?.name? | default "") == "edgeserve-reload-policy" }))

# Task 2: the Deployment is not paused.
let not_paused = (($spec.paused? | default false) == false)

# Task 3: no readiness gate whose condition nobody sets.
let gates = ($pod.readinessGates? | default [])

# Task 4: the Service routes cluster-internal traffic to endpoints on every node, and selects the Pods.
let itp = ($s.spec?.internalTrafficPolicy? | default "Cluster" | into string)
let sel = ($s.spec?.selector? | default {})
let sel_ok = (($sel | columns | length) > 0 and ($sel | columns | all {|k| ($labels | get -o $k) == ($sel | get $k) }))

let checks = [
  {ok: ($cm_ok and ($pol_vols | length) > 0 and $mount_ok and not $env_from_policy)
   msg: "Task 1: the api container must read the reload policy from the ConfigMap edgeserve-reload-policy mounted as a directory volume, readOnly: true, with no subPath or subPathExpr (a subPath mount never receives ConfigMap updates), and not from an environment variable (env values are fixed at container start); the ConfigMap must not be immutable."}
  {ok: $not_paused
   msg: "Task 2: the Deployment must not be paused (spec.paused: true); while it is paused, a change to the Pod template starts no rollout and the running Pods stay as they are."}
  {ok: (($gates | length) == 0)
   msg: "Task 3: the Pod template must not list readinessGates; a gate whose condition is missing from the Pod status defaults to False, so the Pods stay not ready and the Service sends them no traffic."}
  {ok: ($itp != "Local" and $sel_ok)
   msg: "Task 4: the Service must not set internalTrafficPolicy: Local (clients on a node without an edgeserve Pod would find no endpoints), and its selector must match the Pod template labels."}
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
