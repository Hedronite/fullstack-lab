#!/bin/sh
# CI gate for lab 45 (trainpub: a nightly promotion gate that runs once, on time, keeps its failed runs, and leaves an audit snapshot behind). POSIX sh; runs on a host with Nushell or inside
# hedronite/fullstack-lab-ops (nu 0.116). Runs check.sh from reference/ and starter/ (check.sh
# never writes into the tree): reference must PASS, starter must FAIL with Task lines, and the
# listed single-edit mutants of the reference must each FAIL on exactly the expected Task.
#   sh ci-gate.sh [log-file]
# The preferred gate is scripts/ci_gate.py --runner docker --image <local image> <this dir>.
# Exit 0 only if every expectation holds; 1 gate broken; 2 setup error.
set -u
here=$(cd "$(dirname "$0")" && pwd)
lab=45-trainpub-promotion-gate-cronjob
log=${1:-${CI_GATE_LOG:-}}
command -v nu >/dev/null || { echo "ci-gate: nu not on PATH" >&2; exit 2; }
[ -f "$here/check.sh" ] || { echo "ci-gate: check.sh missing" >&2; exit 2; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/ci-gate.XXXXXX") || exit 2
trap 'rm -rf "$tmp"' EXIT
ok=0
{
  echo "# lab 45 CI gate, $(date '+%Y-%m-%d %H:%M %Z'), nu $(nu --version)"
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
1|cronjob.yaml|  concurrencyPolicy: Forbid\n|  concurrencyPolicy: Allow\n
1|cronjob.yaml|  startingDeadlineSeconds: 7200\n|  startingDeadlineSeconds: 86400\n
1|cronjob.yaml|  startingDeadlineSeconds: 7200\n|  # no starting deadline\n
1|cronjob.yaml|  startingDeadlineSeconds: 7200\n|  startingDeadlineSeconds: 5\n
1|cronjob.yaml|  timeZone: "Etc/UTC"\n|  timeZone: "Etc/UTC"\n  suspend: true\n
2|cronjob.yaml|  failedJobsHistoryLimit: 3\n|  failedJobsHistoryLimit: 0\n
3|cronjob.yaml|          restartPolicy: Never|          restartPolicy: Always
4|hpa.yaml|  minReplicas: 2\n|  minReplicas: 0\n
4|hpa.yaml|    name: edgeserve\n  minReplicas|    name: edge-serve\n  minReplicas
5|snapshot.yaml|deletionPolicy: Retain|deletionPolicy: Delete
5|snapshot.yaml|    persistentVolumeClaimName: model-store|    persistentVolumeClaimName: model-store-old
MUTANTS
  if [ "$ok" -eq 0 ]; then echo "GATE OK: reference PASS, starter FAIL, $n mutants FAIL on their own task"; else echo "GATE BROKEN"; fi
} > "$tmp/log" 2>&1
[ -n "$log" ] && cp "$tmp/log" "$log"
cat "$tmp/log"
exit "$ok"
