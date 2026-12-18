#!/bin/sh
# CI gate for lab 44 (edgeserve: a live reload that reaches the running Pods). POSIX sh; runs on a host with Nushell or inside
# hedronite/fullstack-lab-ops (nu 0.116). Runs check.sh from reference/ and starter/ (check.sh
# never writes into the tree): reference must PASS, starter must FAIL with Task lines, and the
# listed single-edit mutants of the reference must each FAIL on exactly the expected Task.
#   sh ci-gate.sh [log-file]
# The preferred gate is scripts/ci_gate.py --runner docker --image <local image> <this dir>.
# Exit 0 only if every expectation holds; 1 gate broken; 2 setup error.
set -u
here=$(cd "$(dirname "$0")" && pwd)
lab=44-edgeserve-live-reload
log=${1:-${CI_GATE_LOG:-}}
command -v nu >/dev/null || { echo "ci-gate: nu not on PATH" >&2; exit 2; }
[ -f "$here/check.sh" ] || { echo "ci-gate: check.sh missing" >&2; exit 2; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/ci-gate.XXXXXX") || exit 2
trap 'rm -rf "$tmp"' EXIT
ok=0
{
  echo "# lab 44 CI gate, $(date '+%Y-%m-%d %H:%M %Z'), nu $(nu --version)"
  for variant in reference starter; do
    echo "================ $variant"
    (cd "$here/$variant" && TMPDIR=$tmp sh "$here/check.sh") > "$tmp/out" 2>&1; rc=$?
    cat "$tmp/out"
    grep -Eq "^RESULT +$lab +fix +(PASS|FAIL)" "$tmp/out" || { echo "GATE $variant: no RESULT line"; ok=1; }
    if [ "$variant" = reference ]; then [ "$rc" -eq 0 ] || ok=1
    else [ "$rc" -eq 1 ] && grep -q '^Task ' "$tmp/out" || ok=1; fi
    echo "GATE $variant check.sh rc=$rc"
  done
  n=0
  while IFS='|' read -r task file from to; do
    [ -n "$file" ] || continue
    n=$((n+1)); m=$tmp/m$n; rm -rf "$m"; cp -R "$here/reference" "$m"
    python3 -c 'import sys; p, a, b = sys.argv[1:4]; a = a.replace("\\n", "\n"); b = b.replace("\\n", "\n"); s = open(p).read(); assert s.count(a) == 1, "mutant anchor not unique"; open(p, "w").write(s.replace(a, b, 1))' "$m/$file" "$from" "$to" || { echo "MUTANT $n ($file): edit failed"; ok=1; continue; }
    cmp -s "$m/$file" "$here/reference/$file" && { echo "MUTANT $n ($file: $from): sed changed nothing"; ok=1; continue; }
    (cd "$m" && TMPDIR=$tmp sh "$here/check.sh") > "$tmp/mout" 2>&1; mrc=$?
    tasks=$(grep -o '^Task [0-9]*' "$tmp/mout" | sort -u | tr '\n' ' ' | sed 's/ $//')
    if [ "$mrc" -eq 1 ] && grep -q "^RESULT $lab fix FAIL" "$tmp/mout" && [ "$tasks" = "Task $task" ]; then
      echo "MUTANT $n ($file: $from -> $to): FAIL on Task $task only, as required"
    else echo "MUTANT $n ($file: $from -> $to): rc=$mrc tasks=[$tasks], expected FAIL on Task $task only"; ok=1; fi
  done <<'MUTANTS'
1|deployment.yaml|              mountPath: /etc/edgeserve\n|              mountPath: /etc/edgeserve/policy.yaml\n              subPath: policy.yaml\n
1|deployment.yaml|              mountPath: /etc/edgeserve\n|              mountPath: /etc/edgeserve\n              subPathExpr: policy.yaml\n
1|deployment.yaml|              mountPath: /etc/edgeserve\n              readOnly: true|              mountPath: /etc/edgeserve\n              readOnly: false
1|configmap.yaml|  name: edgeserve-reload-policy\ndata:\n|  name: edgeserve-reload-policy\nimmutable: true\ndata:\n
2|deployment.yaml|  replicas: 3\n|  replicas: 3\n  paused: true\n
3|deployment.yaml|    spec:\n      volumes:\n|    spec:\n      readinessGates:\n        - conditionType: example.com/model-warm\n      volumes:\n
4|service.yaml|  type: ClusterIP\n|  type: ClusterIP\n  internalTrafficPolicy: Local\n
4|service.yaml|    app: edgeserve|    app: edge-serve
MUTANTS
  if [ "$ok" -eq 0 ]; then echo "GATE OK: reference PASS, starter FAIL, $n mutants FAIL on their own task"; else echo "GATE BROKEN"; fi
} > "$tmp/log" 2>&1
[ -n "$log" ] && cp "$tmp/log" "$log"
cat "$tmp/log"
exit "$ok"
