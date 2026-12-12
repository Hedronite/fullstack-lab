#!/bin/sh
# Lab 28 (canary against control: policy validation, the same window, thin readings, a postcondition gate) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap), the graders
# are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 28-canary-against-control-pooled-and-gated fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=28-canary-against-control-pooled-and-gated
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# Readings as a monitoring system records them, both versions mixed (ts in seconds).
CLEAN='readings = [
      { ts = 0, version = "v1", requests = 3000, errors = 15 }, { ts = 0, version = "v2", requests = 300, errors = 2 },
      { ts = 60, version = "v1", requests = 3000, errors = 15 }, { ts = 60, version = "v2", requests = 300, errors = 1 },
    ]'
printf '%s\n' 'run "task1_same_version_refused" {
  command = plan
  variables {
    policy = { canary = "v2", control = "v2", max_excess_pct = 2, min_requests = 20 }
    '"$CLEAN"'
  }
  expect_failures = [var.policy]
}' > tests/task1.tftest.hcl
# beforeafter: a shared incident lifts both versions during the canary; the quiet control from before it started must not count.
printf '%s\n' 'run "task2_same_window_only" {
  command = plan
  variables {
    readings = [
      { ts = -600, version = "v1", requests = 6000, errors = 6 }, { ts = -300, version = "v1", requests = 6000, errors = 6 },
      { ts = 0, version = "v1", requests = 3000, errors = 75 }, { ts = 0, version = "v2", requests = 200, errors = 6 },
      { ts = 60, version = "v1", requests = 3000, errors = 75 }, { ts = 60, version = "v2", requests = 200, errors = 6 },
    ]
  }
  assert {
    condition     = output.pooled.control.requests == 6000 && output.pooled.control.errors == 150 && output.verdict == "good"
    error_message = "Task 2: control readings count only inside the canary window (0..60): control 150/6000, verdict good."
  }
}' > tests/task2.tftest.hcl
# thin_spike: one 10-request canary reading that failed entirely, then two busy clean ones.
printf '%s\n' 'run "task3_thin_left_out" {
  command = plan
  variables {
    readings = [
      { ts = 0, version = "v1", requests = 2000, errors = 20 }, { ts = 0, version = "v2", requests = 10, errors = 10 },
      { ts = 60, version = "v1", requests = 2000, errors = 20 }, { ts = 60, version = "v2", requests = 200, errors = 2 },
      { ts = 120, version = "v1", requests = 2000, errors = 20 }, { ts = 120, version = "v2", requests = 200, errors = 2 },
    ]
  }
  assert {
    condition     = output.pooled.canary.requests == 400 && output.pooled.canary.errors == 4 && output.verdict == "good"
    error_message = "Task 3: a reading under min_requests is left out of the pool: canary 4/400, verdict good."
  }
}
run "task3_thin_is_insufficient" {
  command = plan
  variables {
    readings = [
      { ts = 0, version = "v1", requests = 2000, errors = 10 }, { ts = 0, version = "v2", requests = 8, errors = 0 },
      { ts = 30, version = "v1", requests = 2000, errors = 10 }, { ts = 30, version = "v2", requests = 10, errors = 1 },
    ]
  }
  assert {
    condition     = output.pooled.canary.requests == 0 && output.verdict == "insufficient"
    error_message = "Task 3: with no canary reading of at least min_requests, nothing is pooled and the verdict is insufficient."
  }
}' > tests/task3.tftest.hcl
# hidden: the canary takes 5% of traffic and fails 20% of it; blended, the service looks fine.
printf '%s\n' 'run "task4_bad_canary_stops_the_plan" {
  command = plan
  variables {
    readings = [
      { ts = 0, version = "v1", requests = 950, errors = 5 }, { ts = 0, version = "v2", requests = 50, errors = 10 },
      { ts = 60, version = "v1", requests = 950, errors = 5 }, { ts = 60, version = "v2", requests = 50, errors = 10 },
      { ts = 120, version = "v1", requests = 950, errors = 5 }, { ts = 120, version = "v2", requests = 50, errors = 10 },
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
    error_message = "Task 4: a canary within the limit must still plan (verdict good)."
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
