#!/bin/sh
# Lab 40 (watchdog silence: a watchdog that notices a worker that is still running but has gone
# silent, with a separate, longer grace for a worker that is still starting) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files and modules/ are copied into a mktemp dir (removed by a trap),
# the graders are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 40-watchdog-silence fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=40-watchdog-silence
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
[ -d "$src/modules" ] || { echo "check.sh: no modules/ in $src" >&2; exit 3; }
cp -R "$src/modules" "$work/ws/" || exit 3
rm -rf "$work/ws/modules/"*/.terraform
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# Layout: the startup grace must be longer than the liveness timeout; periods and thresholds are whole numbers >= 1.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_grace_not_longer_refused" {
  command = plan
  variables {
    layout = { period_s = 10, failure_threshold = 3, startup_grace_s = 30 }
  }
  expect_failures = [var.layout]
}
run "task1_zero_period_refused" {
  command = plan
  variables {
    layout = { period_s = 0, failure_threshold = 3, startup_grace_s = 60 }
  }
  expect_failures = [var.layout]
}
run "task1_valid_layout_plans" {
  command = plan
  variables {
    layout  = { period_s = 10, failure_threshold = 3, startup_grace_s = 31 }
    workers = { api = { phase = "live", silent_s = 5 } }
  }
  assert {
    condition     = output.decisions["api"] == "ok"
    error_message = "Task 1: a layout with startup_grace_s 31 above the 30 s liveness timeout is valid and plans."
  }
}
HCL
# Liveness timeout: period_s x failure_threshold (30 s with the defaults), not a sum or a single period.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_live_worker_inside_timeout" {
  command = plan
  variables {
    workers = { api = { phase = "live", silent_s = 20 } }
  }
  assert {
    condition     = output.deadlines["api"] == 30 && output.decisions["api"] == "ok"
    error_message = "Task 2: a live worker silent for 20 s has a 30 s deadline (10 x 3) and is ok."
  }
}
run "task2_live_worker_past_timeout" {
  command = plan
  variables {
    workers = { api = { phase = "live", silent_s = 45 } }
  }
  expect_failures = [terraform_data.silence_gate]
}
run "task2_other_timing" {
  command = plan
  variables {
    layout  = { period_s = 5, failure_threshold = 4, startup_grace_s = 60 }
    workers = { api = { phase = "live", silent_s = 15 } }
  }
  assert {
    condition     = output.deadlines["api"] == 20 && output.decisions["api"] == "ok"
    error_message = "Task 2: with period_s 5 and failure_threshold 4 the deadline is 20 s, so 15 s of silence is ok."
  }
}
HCL
# Startup grace: a worker that is still starting is judged by startup_grace_s, not the liveness timeout.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_slow_starter_protected" {
  command = plan
  variables {
    workers = { indexer = { phase = "starting", silent_s = 40 } }
  }
  assert {
    condition     = output.deadlines["indexer"] == 60 && output.decisions["indexer"] == "ok"
    error_message = "Task 3: a starting worker silent for 40 s is inside its 60 s startup grace and is ok."
  }
}
run "task3_starter_past_grace" {
  command = plan
  variables {
    workers = {
      indexer = { phase = "starting", silent_s = 61 }
      api     = { phase = "live", silent_s = 5 }
    }
  }
  expect_failures = [terraform_data.silence_gate]
}
HCL
# The boundary: silence equal to the deadline counts as past it. period_s 2 x failure_threshold 2 = 4 s,
# the same as 2 + 2, so this task tests only the boundary, not how the timeout is computed.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_live_at_deadline" {
  command = plan
  variables {
    layout  = { period_s = 2, failure_threshold = 2, startup_grace_s = 20 }
    workers = { api = { phase = "live", silent_s = 4 } }
  }
  expect_failures = [terraform_data.silence_gate]
}
run "task4_live_just_before_deadline" {
  command = plan
  variables {
    layout  = { period_s = 2, failure_threshold = 2, startup_grace_s = 20 }
    workers = { api = { phase = "live", silent_s = 3 } }
  }
  assert {
    condition     = output.decisions["api"] == "ok" && length(output.silent) == 0
    error_message = "Task 4: a live worker silent for 3 s is still inside its 4 s deadline."
  }
}
HCL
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
