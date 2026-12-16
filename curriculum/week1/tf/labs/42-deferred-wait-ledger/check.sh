#!/bin/sh
# Lab 42 (deferred wait ledger: how long each deferred replica waited and how its wait ended, as
# replaced, recovered on its own, or still waiting with an "at least" age; an existing ledger record
# adopted by import) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap),
# the graders are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 42-deferred-wait-ledger fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=42-deferred-wait-ledger
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# Input validation: a wait cannot end before it opened or after its record ended, and record_end
# cannot be before opened.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_replaced_before_opened_refused" {
  command = plan
  variables {
    waits = [{ replica = "replica-b", opened = 30, replaced_at = 20, record_end = 90 }]
  }
  expect_failures = [var.waits]
}
run "task1_recovered_after_record_end_refused" {
  command = plan
  variables {
    waits = [{ replica = "replica-b", opened = 10, recovered_at = 95, record_end = 90 }]
  }
  expect_failures = [var.waits]
}
run "task1_record_end_before_opened_refused" {
  command = plan
  variables {
    waits = [{ replica = "replica-d", opened = 50, record_end = 40 }]
  }
  expect_failures = [var.waits]
}
run "task1_valid_waits_plan" {
  command = plan
  variables {
    waits = [
      { replica = "replica-b", opened = 10, replaced_at = 10, record_end = 90 },
      { replica = "replica-c", opened = 90, record_end = 90 },
    ]
  }
  assert {
    condition     = output.report.deferrals == 2 && output.report.replaced_wait_s == [0] && output.report.still_waiting == 1
    error_message = "Task 1: a replacement at the opening ts and a record that ends at the opening ts are valid; both waits are 0 s."
  }
}
HCL
# How a wait ended: a replica that recovered on its own while still deferred is never replaced, so a
# recovery no later than the replacement ends the wait as recovered, at the recovery ts.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_recovered_before_replacement" {
  command = plan
  variables {
    waits = [
      { replica = "replica-b", opened = 10, recovered_at = 25, replaced_at = 60, record_end = 90 },
      { replica = "replica-c", opened = 10, replaced_at = 60, record_end = 90 },
    ]
  }
  assert {
    condition     = output.waits[0] == "replica-b defer 10 recovered 25 wait 15"
    error_message = "Task 2: replica-b recovered at 25 and was not replaced, so its wait ended as recovered after 15 s, not as replaced at 60."
  }
  assert {
    condition     = output.report.recovered == 1 && output.report.replaced == 1 && output.report.recovered_wait_s == [15] && output.report.replaced_wait_s == [50]
    error_message = "Task 2: one recovered wait of 15 s and one replaced wait of 50 s; recovered waits are not blended into replaced_wait_s."
  }
}
run "task2_recovered_at_replacement_ts" {
  command = plan
  variables {
    waits = [{ replica = "replica-a", opened = 20, recovered_at = 35, replaced_at = 35, record_end = 80 }]
  }
  assert {
    condition     = output.waits[0] == "replica-a defer 20 recovered 35 wait 15" && output.report.recovered == 1 && output.report.replaced == 0
    error_message = "Task 2: a recovery recorded at the same ts as the replacement is a recovery (no later than the replacement)."
  }
}
run "task2_recovery_only" {
  command = plan
  variables {
    waits = [{ replica = "replica-a", opened = 20, recovered_at = 50, record_end = 80 }]
  }
  assert {
    condition     = output.waits[0] == "replica-a defer 20 recovered 50 wait 30" && output.report.recovered_wait_s == [30]
    error_message = "Task 2: replica-a recovered at 50 with no replacement, so its wait is recovered after 30 s."
  }
}
HCL
# Still waiting: a wait with no end is kept, with an "at least" age from the record end, never dropped
# and never counted as replaced.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_default_keeps_still_waiting" {
  command = plan
  assert {
    condition     = output.report.still_waiting == 2 && output.report.still_waiting_at_least_s == [50, 20]
    error_message = "Task 3: replica-d (opened 40) and replica-a (opened 70) are still waiting when the record ends at 90, at least 50 s and 20 s."
  }
  assert {
    condition     = output.report.replaced == 1 && output.report.replaced_wait_s == [50] && output.report.deferrals == 4
    error_message = "Task 3: still-waiting replicas are not counted as replaced; deferrals 4, replaced 1."
  }
  assert {
    condition     = output.waits[2] == "replica-d defer 40 still_waiting at_least 50" && output.waits[3] == "replica-a defer 70 still_waiting at_least 20"
    error_message = "Task 3: the waits lines report replica-d and replica-a as still_waiting with an at_least age."
  }
}
run "task3_all_still_waiting" {
  command = plan
  variables {
    waits = [
      { replica = "replica-c", opened = 20, record_end = 45 },
      { replica = "replica-b", opened = 20, record_end = 45 },
    ]
  }
  assert {
    condition     = output.report.still_waiting == 2 && output.report.still_waiting_at_least_s == [25, 25] && output.report.replaced == 0 && output.report.recovered == 0
    error_message = "Task 3: two waits still open at 45 are both still waiting, at least 25 s each, and neither is replaced."
  }
  assert {
    condition     = join(",", output.waits) == "replica-b defer 20 still_waiting at_least 25,replica-c defer 20 still_waiting at_least 25"
    error_message = "Task 3: waits that opened at the same ts are listed by replica name."
  }
}
HCL
# Import: the ledger record written by an earlier tool is adopted by its id, not created again.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_adopts_existing_ledger" {
  command = apply
  assert {
    condition     = output.ledger_id == "7d3e9a10-4b2c-4f6e-9a51-000000000042"
    error_message = "Task 4: the ledger record must be adopted by import with the id in ledger_id, not created as a new record."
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
