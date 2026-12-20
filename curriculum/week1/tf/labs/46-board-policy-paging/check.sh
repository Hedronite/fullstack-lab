#!/bin/sh
# Lab 46 (board policy paging: which boards page a person, decided by the policy list of
# (user_impact, attention) pairs; a deferred replica is still serving) checker. POSIX sh.
# Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs sh check.sh).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap),
# the graders are written there, and terraform runs under env -i with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one RESULT task<N> PASS|FAIL line per task, then RESULT 46-board-policy-paging fix PASS|FAIL;
# exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=46-board-policy-paging
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3

# Task 1: the floor is a whole number of at least 1; bad floors are refused, a floor of 1 is fine.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_floor_zero_refused" {
  command = plan
  variables { floor = 0 }
  expect_failures = [var.floor]
}
run "task1_floor_negative_refused" {
  command = plan
  variables { floor = -2 }
  expect_failures = [var.floor]
}
run "task1_floor_fraction_refused" {
  command = plan
  variables { floor = 2.5 }
  expect_failures = [var.floor]
}
run "task1_floor_one_allowed" {
  command = plan
  variables {
    floor             = 1
    hung_units        = 0
    deferred_replicas = 0
  }
  assert {
    condition     = output.available == 1
    error_message = "Task 1: a floor of 1 is valid, and with no hung units available is 1."
  }
}
HCL

# Task 2: a board pages only when its (user_impact, attention) pair is in the policy.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_default_policy" {
  command = plan
  assert {
    condition     = output.boards[1] == "quiet board=deferral user_impact=unaffected attention=watch"
    error_message = "Task 2: an open deferral reads unaffected and watch; that pair is not in the policy, so the board stays quiet."
  }
  assert {
    condition     = output.boards[5] == "quiet board=odd user_impact=degraded attention=watch"
    error_message = "Task 2: degraded and watch is not a policy pair, so the board stays quiet even though attention is not none."
  }
  assert {
    condition     = output.boards[0] == "quiet board=week user_impact=unaffected attention=none" && output.boards[2] == "page board=hang user_impact=degraded attention=act" && output.boards[3] == "page board=gave-up user_impact=users_affected attention=act" && output.boards[4] == "page board=untrusted user_impact=unknown attention=investigate"
    error_message = "Task 2: a finished repair stays quiet; degraded/act, users_affected/act and unknown/investigate page."
  }
}
run "task2_custom_policy" {
  command = plan
  variables {
    policy = [{ user_impact = "unaffected", attention = "watch" }]
    boards = [
      { name = "deferral", user_impact = "unaffected", attention = "watch" },
      { name = "hang", user_impact = "degraded", attention = "act" },
    ]
  }
  assert {
    condition     = output.boards[0] == "page board=deferral user_impact=unaffected attention=watch" && output.boards[1] == "quiet board=hang user_impact=degraded attention=act"
    error_message = "Task 2: with a policy of only unaffected/watch, the deferral pages and the degraded/act board stays quiet; the policy decides."
  }
}
HCL

# Task 3: available = floor - hung units; deferred replicas are still serving.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_default_counts" {
  command = plan
  assert {
    condition     = output.available == 2
    error_message = "Task 3: floor 3 minus 1 hung unit is 2 available; the deferred replica is still serving and is not subtracted."
  }
}
run "task3_deferrals_do_not_count" {
  command = plan
  variables {
    floor             = 4
    hung_units        = 0
    deferred_replicas = 3
  }
  assert {
    condition     = output.available == 4
    error_message = "Task 3: three deferred replicas and no hung units leave all 4 available."
  }
}
run "task3_hung_units_count" {
  command = plan
  variables {
    floor             = 3
    hung_units        = 3
    deferred_replicas = 0
  }
  assert {
    condition     = output.available == 0
    error_message = "Task 3: three hung units with a floor of 3 leave 0 available."
  }
}
HCL

# Task 4: the summary agrees with the board lines: pages counts the lines that start with "page".
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_summary_default" {
  command = apply
  assert {
    condition     = output.summary.boards == length(output.boards) && output.summary.pages == length([for l in output.boards : l if startswith(l, "page ")]) && output.summary.quiet == length([for l in output.boards : l if startswith(l, "quiet ")])
    error_message = "Task 4: summary.boards, summary.pages and summary.quiet must match the board lines."
  }
  assert {
    condition     = output.summary.pages + output.summary.quiet == output.summary.boards
    error_message = "Task 4: pages + quiet must equal boards."
  }
}
run "task4_only_investigate" {
  command = plan
  variables {
    boards = [{ name = "untrusted", user_impact = "unknown", attention = "investigate" }]
  }
  assert {
    condition     = output.summary.pages == length([for l in output.boards : l if startswith(l, "page ")]) && output.summary.quiet == 0
    error_message = "Task 4: with one board that pages, summary.pages must be 1 and summary.quiet 0."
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
    echo "$out" | grep -E "^Error:|Task [0-9]:|Missing expected failure|Unsupported|Invalid" | head -3 | sed "s/^/  task$t detail: /"
  else
    echo "RESULT task$t PASS"
  fi
  rm -f "$work/ws/terraform.tfstate" "$work/ws/terraform.tfstate.backup"
done
echo "RESULT $lab fix $r"
[ "$r" = PASS ]
