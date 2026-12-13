#!/bin/sh
# CI gate for lab 39 (held: a rollout that keeps the last good version serving). POSIX sh; runs on a host with
# Nushell or inside hedronite/fullstack-lab-ops (nu 0.116). Runs check.sh from reference/ and
# starter/ (check.sh never writes into the tree): reference must PASS, starter must FAIL with Task
# lines, and the listed single-edit mutants of the reference must each FAIL on exactly the expected Task.
#   sh ci-gate.sh [log-file]
# The preferred gate is scripts/ci_gate.py --runner docker --image <local image> <this dir>.
# Exit 0 only if every expectation holds; 1 gate broken; 2 setup error.
set -u
here=$(cd "$(dirname "$0")" && pwd)
lab=39-held-rollout-last-good-serves
log=${1:-${CI_GATE_LOG:-}}
command -v nu >/dev/null || { echo "ci-gate: nu not on PATH" >&2; exit 2; }
[ -f "$here/check.sh" ] || { echo "ci-gate: check.sh missing" >&2; exit 2; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/ci-gate.XXXXXX") || exit 2
trap 'rm -rf "$tmp"' EXIT
ok=0
{
  echo "# lab 39 CI gate, $(date '+%Y-%m-%d %H:%M %Z'), nu $(nu --version)"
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
    sed "s|$from|$to|" "$m/$file" > "$m/$file.new" && mv "$m/$file.new" "$m/$file"
    cmp -s "$m/$file" "$here/reference/$file" && { echo "MUTANT $n ($file: $from): sed changed nothing"; ok=1; continue; }
    (cd "$m" && TMPDIR=$tmp sh "$here/check.sh") > "$tmp/mout" 2>&1; mrc=$?
    tasks=$(grep -o '^Task [0-9]*' "$tmp/mout" | sort -u | tr '\n' ' ' | sed 's/ $//')
    if [ "$mrc" -eq 1 ] && grep -q "^RESULT $lab fix FAIL" "$tmp/mout" && [ "$tasks" = "Task $task" ]; then
      echo "MUTANT $n ($file: $from -> $to): FAIL on Task $task only, as required"
    else echo "MUTANT $n ($file: $from -> $to): rc=$mrc tasks=[$tasks], expected FAIL on Task $task only"; ok=1; fi
  done <<'MUTANTS'
1|deployment.yaml|    type: RollingUpdate|    type: Recreate
1|deployment.yaml|      maxUnavailable: 0|      maxUnavailable: 1
1|deployment.yaml|      maxSurge: 1|      maxSurge: 0
2|deployment.yaml|              path: /readyz|              path: /healthz
2|deployment.yaml|          readinessProbe:|          livenessProbe:
3|deployment.yaml|  progressDeadlineSeconds: 300|  progressDeadlineSeconds: 86400
3|deployment.yaml|  progressDeadlineSeconds: 300|  progressDeadlineSecondz: 300
3|deployment.yaml|  minReadySeconds: 10|  minReadySeconds: 300
4|deployment.yaml|  revisionHistoryLimit: 5|  revisionHistoryLimit: 0
4|deployment.yaml|  revisionHistoryLimit: 5|  revisionHistoryLimit: 1
5|deployment.yaml|        version: v2|        version: v1
5|deployment.yaml|held:v2|held:v3
5|deployment.yaml|^      app: held$|      version: v2
6|pipeline.sh|{ kubectl rollout undo deployment/held; exit 1; }|true
6|pipeline.sh| --timeout=360s||
6|pipeline.sh|; exit 1; }|; }
MUTANTS
  if [ "$ok" -eq 0 ]; then echo "GATE OK: reference PASS, starter FAIL, $n mutants FAIL on their own task"; else echo "GATE BROKEN"; fi
} > "$tmp/log" 2>&1
[ -n "$log" ] && cp "$tmp/log" "$log"
cat "$tmp/log"
exit "$ok"
