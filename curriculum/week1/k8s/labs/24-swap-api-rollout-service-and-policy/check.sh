#!/bin/sh
# Lab 24 (swap-api rollout, service and policy) checker, POSIX sh. Run it from a starter/ or
# reference/ tree (scripts/ci_gate.py copies it next to the manifests and runs `sh check.sh`).
# Static only: it parses deployment.yaml, service.yaml and networkpolicy.yaml with Nushell
# (`from yaml`) and never calls kubectl or a cluster. It never writes into the tree: the Nushell
# script goes into a mktemp dir removed by a trap, and nu runs through `env -i` with only PATH,
# LANG and a throwaway HOME.
# Prints one `Task n:` line per failed check, then `RESULT 24-swap-api-rollout-service-and-policy fix PASS|FAIL`.
# Exit 0 PASS, 1 FAIL, 3 setup problem (no nu, a missing or unparseable file): no RESULT line.
set -u
lab=24-swap-api-rollout-service-and-policy
src=$(pwd)
command -v nu >/dev/null || { echo "check.sh: nu (Nushell) not on PATH" >&2; exit 3; }
for f in deployment.yaml service.yaml networkpolicy.yaml; do
  [ -f "$src/$f" ] || { echo "check.sh: $f missing in $src" >&2; exit 3; }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
mkdir -p "$work/home" || exit 3
cat > "$work/check.nu" <<'HEDRONITE_NU_EOF'
# Hedronite lab 24 checker (Nushell). Reads the three manifests from the current directory.
let d = (open --raw deployment.yaml | from yaml)
let s = (open --raw service.yaml | from yaml)
let np = (open --raw networkpolicy.yaml | from yaml)

let tpl = ($d.spec?.template? | default {})
let labels = ($tpl.metadata?.labels? | default {})
let c = ($tpl.spec?.containers? | default [] | get -o 0 | default {})
let image = ($c.image? | default "")
let ru = ($d.spec?.strategy?.rollingUpdate? | default {})
let max_unavail = ($ru.maxUnavailable? | default "25%" | into string)
let max_surge = ($ru.maxSurge? | default "25%" | into string)
let rev = ($d.spec?.revisionHistoryLimit? | default 10)
let pd = ($d.spec?.progressDeadlineSeconds? | default 600)
let mrs = ($d.spec?.minReadySeconds? | default 0)
let port_names = ($c.ports? | default [] | each {|p| $p.name? | default "" })

let sel = ($s.spec?.selector? | default {})
let sel_ok = (($sel | columns | length) > 0 and ($sel | columns | all {|k| ($labels | get -o $k) == ($sel | get $k) }))
let tp = ($s.spec?.ports? | default [] | get -o 0 | default {} | get -o targetPort)
let tp_ok = (($tp | describe) == "string" and ($port_names | any {|n| $n == $tp }))

let pol_types = ($np.spec?.policyTypes? | default [])
let np_sel = ($np.spec?.podSelector?.matchLabels?.app? | default "")
let ingress = ($np.spec?.ingress? | default [])
let egress = ($np.spec?.egress? | default [])
let peers_ok = (($ingress | length) > 0 and ($ingress | all {|r|
  let from = ($r.from? | default [])
  (($from | length) > 0) and ($from | all {|p| (($p.podSelector?.matchLabels?.app? | default "") == "gateway") })
}))
let ing_port_ok = ($ingress | any {|r| ($r.ports? | default [] | any {|p| (($p.port? | into string) in ["8080" "http"]) and (($p.protocol? | default "TCP") == "TCP") }) })
let dns_peer = {|p|
  let ns_ok = (($p.namespaceSelector?.matchLabels? | default {} | get -o "kubernetes.io/metadata.name") == "kube-system")
  let pod_ok = (($p.podSelector?.matchLabels? | default {} | get -o "k8s-app") == "kube-dns")
  $ns_ok and $pod_ok
}
let dns_rule = {|r|
  let to = ($r.to? | default [])
  let ports = ($r.ports? | default [])
  let peers_ok = (($to | length) > 0 and ($to | all $dns_peer))
  let udp_ok = ($ports | any {|p| ($p.port? | into string) == "53" and ($p.protocol? | default "TCP") == "UDP" })
  let tcp_ok = ($ports | any {|p| ($p.port? | into string) == "53" and ($p.protocol? | default "TCP") == "TCP" })
  $peers_ok and $udp_ok and $tcp_ok
}
let egress_ok = (($egress | length) > 0 and ($egress | all $dns_rule))

let checks = [
  {ok: (($d.spec?.strategy?.type? | default "RollingUpdate") == "RollingUpdate" and ($max_unavail in ["0" "0%"]) and not ($max_surge in ["0" "0%"]))
   msg: "Task 1: the rolling update must keep every Pod serving: maxUnavailable 0 and a maxSurge above 0 (maxSurge cannot be 0 when maxUnavailable is 0)."}
  {ok: ($rev >= 5)
   msg: "Task 2: revisionHistoryLimit must be 5 or more; at 0 the old ReplicaSets are cleaned up and a bad rollout cannot be undone."}
  {ok: ($pd > 0 and $pd <= 600)
   msg: "Task 2: progressDeadlineSeconds must be 600 or less so a stuck rollout is reported as failed in a bounded time."}
  {ok: ($c.readinessProbe? != null and $c.livenessProbe? != null and (($c.livenessProbe?.failureThreshold? | default 3) >= 3) and $mrs >= 5)
   msg: "Task 3: the container needs a readinessProbe and a livenessProbe (failureThreshold 3 or more), and the Deployment needs minReadySeconds of 5 or more, so a new Pod is not counted available too early."}
  {ok: (($image =~ ':[^:/]+$' and not ($image | str ends-with ':latest')) or ($image | str contains '@sha256:'))
   msg: "Task 4: the image is unpinned (no tag, or :latest), so a rollback target is not the same program every time."}
  {ok: $sel_ok
   msg: "Task 5: the Service selector must be non-empty and every key and value must match the Pod template labels, or the Service has no endpoints."}
  {ok: $tp_ok
   msg: "Task 5: the Service targetPort must be the name of a container port (a string such as http), not a number that can drift from the container."}
  {ok: ($np_sel == "swap-api" and ($pol_types | any {|t| $t == "Ingress" }) and ($pol_types | any {|t| $t == "Egress" }))
   msg: "Task 6: the NetworkPolicy must select the swap-api Pods and list both Ingress and Egress in policyTypes."}
  {ok: ($peers_ok and $ing_port_ok)
   msg: "Task 6: ingress must come only from Pods labelled app=gateway (no empty podSelector) and only on TCP 8080 (or the port name http)."}
  {ok: $egress_ok
   msg: "Task 7: egress must allow only DNS: one peer that selects kube-system by namespace and the k8s-app=kube-dns Pods together, on port 53 for both UDP and TCP."}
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
