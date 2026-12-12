#!/bin/sh
# Lab 32 (repair flap card: a bounded flap policy, a recent window, a flap threshold, the reason on the card) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap), the graders
# are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 32-repair-flap-card fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=32-repair-flap-card
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_zero_window_refused" {
  command = plan
  variables {
    policy = { window = 0, flap_at = 3 }
    now    = 100
  }
  expect_failures = [var.policy]
}
run "task1_threshold_of_one_refused" {
  command = plan
  variables {
    policy = { window = 60, flap_at = 1 }
    now    = 100
  }
  expect_failures = [var.policy]
}
HCL
# The window: an action exactly 60 s old counts, one 61 s old does not, and old repairs are settled, not flapping.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_window_edge_counts" {
  command = plan
  variables {
    now     = 100
    actions = [{ t = 40, action = "restart", reason = "out of memory" }, { t = 100, action = "restart", reason = "out of memory" }]
  }
  assert {
    condition     = output.in_window == 2 && output.total == 2
    error_message = "Task 2: an action exactly window (60) seconds old still counts as recent."
  }
}
run "task2_one_second_past_edge_drops" {
  command = plan
  variables {
    now     = 100
    actions = [{ t = 39, action = "restart", reason = "out of memory" }, { t = 100, action = "restart", reason = "out of memory" }]
  }
  assert {
    condition     = output.in_window == 1 && output.total == 2
    error_message = "Task 2: an action 61 seconds old is outside the window but stays in the total."
  }
}
run "task2_old_repairs_settled" {
  command = plan
  variables {
    now = 200
    actions = [
      { t = 0, action = "restart", reason = "probe failed" },
      { t = 10, action = "restart", reason = "probe failed" },
      { t = 20, action = "rollback", reason = "eval gate failed" },
    ]
  }
  assert {
    condition     = output.state == "settled" && output.next_action == "none" && output.total == 3
    error_message = "Task 2: three repairs all older than the window are settled, not flapping."
  }
}
HCL
# The threshold: flap_at actions inside the window is flapping (the gate stops the plan); one fewer is acting.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_at_threshold_flaps" {
  command = plan
  variables {
    now = 110
    actions = [
      { t = 50, action = "restart", reason = "out of memory" },
      { t = 70, action = "restart", reason = "out of memory" },
      { t = 100, action = "restart", reason = "out of memory" },
    ]
  }
  expect_failures = [terraform_data.panel_gate]
}
run "task3_below_threshold_acts" {
  command = plan
  variables {
    now = 110
    actions = [
      { t = 70, action = "restart", reason = "out of memory" },
      { t = 100, action = "restart", reason = "out of memory" },
    ]
  }
  assert {
    condition     = output.state == "acting" && output.next_action == "watch" && output.aria_live == "polite"
    error_message = "Task 3: two actions with flap_at 3 is acting (watch, polite)."
  }
}
HCL
# The card: the message names the last action, its reason and its age; an unreadable or future line is unknown.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_reason_on_card" {
  command = plan
  variables {
    now     = 130
    actions = [{ t = 100, action = "restart", reason = "out of memory" }]
  }
  assert {
    condition     = strcontains(output.message, "restart") && strcontains(output.message, "30s") && strcontains(output.message, "out of memory")
    error_message = "Task 4: the card names the last action, its age (30s) and its reason (out of memory)."
  }
}
run "task4_rollback_reason_on_card" {
  command = plan
  variables {
    now     = 125
    actions = [{ t = 100, action = "restart", reason = "out of memory" }, { t = 120, action = "rollback", reason = "eval gate failed" }]
  }
  assert {
    condition     = strcontains(output.message, "rollback 5s ago") && strcontains(output.message, "eval gate failed")
    error_message = "Task 4: the card names the newest action (rollback, 5s, eval gate failed)."
  }
}
run "task4_empty_reason_unknown" {
  command = plan
  variables {
    now     = 130
    actions = [{ t = 100, action = "restart", reason = "" }]
  }
  expect_failures = [terraform_data.panel_gate]
}
run "task4_future_action_unknown" {
  command = plan
  variables {
    now     = 50
    actions = [{ t = 100, action = "restart", reason = "out of memory" }]
  }
  expect_failures = [terraform_data.panel_gate]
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
