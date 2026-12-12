#!/bin/sh
# Lab 29 (trusted sources and replays: policy validation, exact trust, replay dedupe, a good-only gate) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap), the graders
# are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 29-trusted-sources-and-replays fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=29-trusted-sources-and-replays
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# Readings as recorded, both versions mixed; source names who reported each one (ts in seconds).
CLEAN='readings = [
      { ts = 0, version = "v1", source = "edge-lb", requests = 3000, errors = 15 }, { ts = 0, version = "v2", source = "edge-lb", requests = 300, errors = 2 },
      { ts = 60, version = "v1", source = "edge-lb", requests = 3000, errors = 15 }, { ts = 60, version = "v2", source = "edge-lb", requests = 300, errors = 1 },
    ]'
printf '%s\n' 'run "task1_empty_trust_list_refused" {
  command = plan
  variables {
    policy = { canary = "v2", control = "v1", max_excess_pct = 2, min_requests = 20, trusted_sources = [] }
    '"$CLEAN"'
  }
  expect_failures = [var.policy]
}
run "task1_version_as_source_refused" {
  command = plan
  variables {
    policy = { canary = "v2", control = "v1", max_excess_pct = 2, min_requests = 20, trusted_sources = ["edge-lb", "v2"] }
    '"$CLEAN"'
  }
  expect_failures = [var.policy]
}' > tests/task1.tftest.hcl
# selfreport: the load balancer sees the canary fail 20%; the canary's own agent reports clean traffic under a name that starts like the trusted one.
printf '%s\n' 'run "task2_exact_trust_only" {
  command = plan
  variables {
    readings = [
      { ts = 0, version = "v1", source = "edge-lb", requests = 950, errors = 5 }, { ts = 0, version = "v2", source = "edge-lb", requests = 50, errors = 10 },
      { ts = 0, version = "v2", source = "edge-lb-v2-agent", requests = 5000, errors = 0 },
      { ts = 60, version = "v1", source = "edge-lb", requests = 950, errors = 5 }, { ts = 60, version = "v2", source = "edge-lb", requests = 50, errors = 10 },
      { ts = 60, version = "v2", source = "edge-lb-v2-agent", requests = 5000, errors = 0 },
    ]
  }
  expect_failures = [terraform_data.promotion_gate]
  assert {
    condition     = output.pooled.canary.requests == 100 && output.pooled.canary.errors == 20 && output.trust.untrusted == 2 && join(",", output.trust.untrusted_sources) == "edge-lb-v2-agent"
    error_message = "Task 2: only exact trusted names count: canary 20/100, 2 untrusted readings from edge-lb-v2-agent."
  }
}' > tests/task2.tftest.hcl
# replay: one bad canary reading and one clean one; the clean one arrives ten times.
printf '%s\n' 'run "task3_replay_counted_once" {
  command = plan
  variables {
    readings = concat([
      { ts = 0, version = "v1", source = "edge-lb", requests = 2000, errors = 20 }, { ts = 0, version = "v2", source = "edge-lb", requests = 200, errors = 40 },
      { ts = 60, version = "v1", source = "edge-lb", requests = 2000, errors = 20 },
    ], [for i in range(10) : { ts = 60, version = "v2", source = "edge-lb", requests = 200, errors = 0 }])
  }
  expect_failures = [terraform_data.promotion_gate]
  assert {
    condition     = output.pooled.canary.requests == 400 && output.pooled.canary.errors == 40 && output.trust.replayed == 9
    error_message = "Task 3: a replayed reading counts once: canary 40/400, 9 replayed."
  }
}' > tests/task3.tftest.hcl
# untrusted_only: the only canary readings come from the canary itself; insufficient must not promote.
printf '%s\n' 'run "task4_insufficient_stops_the_plan" {
  command = plan
  variables {
    readings = [
      { ts = 0, version = "v1", source = "edge-lb", requests = 2000, errors = 10 }, { ts = 0, version = "v2", source = "v2-agent", requests = 900, errors = 0 },
      { ts = 60, version = "v1", source = "edge-lb", requests = 2000, errors = 10 }, { ts = 60, version = "v2", source = "v2-agent", requests = 900, errors = 0 },
    ]
  }
  expect_failures = [terraform_data.promotion_gate]
}
run "task4_good_canary_plans" {
  command = plan
  variables {
    '"$CLEAN"'
  }
  assert {
    condition     = output.verdict == "good"
    error_message = "Task 4: a canary within the limit, from trusted readings, must still plan (verdict good)."
  }
}' > tests/task4.tftest.hcl
if ! tf init -backend=false -input=false -no-color >/dev/null 2>&1; then
  echo "check.sh: terraform init failed; no verdict" >&2
  exit 3
fi
r=PASS
for t in 1 2 3 4; do
  out=$(tf test -no-color -filter=tests/task$t.tftest.hcl 2>&1); rc=$?
  if [ "$rc" -ne 0 ]; then
    r=FAIL; echo "RESULT task$t FAIL"
    echo "$out" | grep -E "^Error:|Task [0-9]:|Missing expected failure" | head -3 | sed "s/^/  task$t detail: /"
  else
    echo "RESULT task$t PASS"
  fi
done
echo "RESULT $lab fix $r"
[ "$r" = PASS ]
