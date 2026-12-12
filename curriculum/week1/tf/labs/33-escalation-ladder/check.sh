#!/bin/sh
# Lab 33 (escalation ladder: a supervisor that escalates to its parent when its own budget runs out,
# and a parent with a budget of its own) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files and modules/ are copied into a mktemp dir (removed by a trap),
# the graders are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 33-escalation-ladder fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=33-escalation-ladder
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
# Budgets: a zero budget for a worker or for the parent is refused.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_zero_worker_budget_refused" {
  command = plan
  variables {
    policy = { intensity = 0, parent_intensity = 2 }
    exited = "api"
  }
  expect_failures = [var.policy]
}
run "task1_zero_parent_budget_refused" {
  command = plan
  variables {
    policy = { intensity = 2, parent_intensity = 0 }
    exited = "api"
  }
  expect_failures = [var.policy]
}
HCL
# The parent's budget: parent_intensity group restarts already in its window means abandon (the gate stops the plan).
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_parent_budget_spent_abandons" {
  command = plan
  variables {
    window        = { api = 2 }
    parent_window = 2
    exited        = "api"
  }
  expect_failures = [terraform_data.escalation_gate]
}
run "task2_parent_budget_left_restarts_group" {
  command = plan
  variables {
    window        = { api = 2 }
    parent_window = 1
    exited        = "api"
  }
  assert {
    condition     = output.decision == "group_restarting" && output.in_incident == 2
    error_message = "Task 2: one group restart in the parent's window with parent_intensity 2 restarts the group (group_in_incident 2)."
  }
}
run "task2_plain_restart" {
  command = plan
  variables {
    exited = "api"
  }
  assert {
    condition     = output.decision == "restarting" && output.in_incident == 1 && output.delay_s == 10
    error_message = "Task 2: a first exit with budget left is one restart (in_incident 1, delay 10)."
  }
}
HCL
# The group stop: every other worker still up stops right to left; the group then starts left to right.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_stop_right_to_left" {
  command = plan
  variables {
    window = { api = 2 }
    exited = "api"
  }
  assert {
    condition     = join(",", output.stopped) == "indexer,db" && join(",", output.then_start) == "db,indexer,api"
    error_message = "Task 3: api escalates; indexer then db stop (reverse start order), then db, indexer, api start."
  }
}
run "task3_down_worker_not_stopped" {
  command = plan
  variables {
    workers = ["db", "cache", "indexer", "api"]
    window  = { db = 2 }
    down    = ["indexer"]
    exited  = "db"
  }
  assert {
    condition     = join(",", output.stopped) == "api,cache"
    error_message = "Task 3: db escalates; indexer is already down, so api then cache stop."
  }
}
HCL
# The delays: a worker restart doubles from 10 s capped at 300 s; a group restart doubles from 30 s capped at 600 s.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_group_delay_doubles" {
  command = plan
  variables {
    policy        = { intensity = 2, parent_intensity = 8 }
    window        = { api = 2 }
    parent_window = 2
    exited        = "api"
  }
  assert {
    condition     = output.decision == "group_restarting" && output.delay_s == 120
    error_message = "Task 4: the third group restart waits 30 x 2^2 = 120 s."
  }
}
run "task4_group_delay_capped" {
  command = plan
  variables {
    policy        = { intensity = 2, parent_intensity = 8 }
    window        = { api = 2 }
    parent_window = 5
    exited        = "api"
  }
  assert {
    condition     = output.decision == "group_restarting" && output.delay_s == 600
    error_message = "Task 4: 30 x 2^5 = 960 s is capped at 600 s."
  }
}
run "task4_worker_delay_capped" {
  command = plan
  variables {
    policy = { intensity = 9, parent_intensity = 2 }
    window = { api = 6 }
    exited = "api"
  }
  assert {
    condition     = output.decision == "restarting" && output.delay_s == 300
    error_message = "Task 4: 10 x 2^6 = 640 s is capped at 300 s for a worker restart."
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
