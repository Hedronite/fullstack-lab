#!/bin/sh
# Lab 35 (heal ledger: honest heal times from a reconciler's own record; open incidents kept as "at least",
# the headline is the median of self-heals, a human fix is not a self-heal, a new incident set replaces the report) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap), the graders
# are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 35-heal-ledger fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=35-heal-ledger
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# Open incidents stay in the report, with an "at least" age, and closed + open = incidents.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_open_incidents_kept" {
  command = plan
  assert {
    condition     = output.report.incidents == 6 && output.report.open == 2 && output.report.closed + output.report.open == output.report.incidents
    error_message = "Task 1: six incidents, two still open; closed + open must equal incidents."
  }
  assert {
    condition     = join(",", output.report.open_at_least_s) == "1,115" && join(",", output.waiting_on_human) == "stuck"
    error_message = "Task 1: open ages are at least 1 s and 115 s, and stuck waits on a person."
  }
}
HCL
# The headline is the median of self-heals; with nothing self-closed there is no median.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_median_not_mean" {
  command = plan
  variables {
    incidents = [
      { capture = "a", unit = "api", start = 0, converged = 10, record_end = 10 },
      { capture = "b", unit = "api", start = 0, converged = 20, record_end = 20 },
      { capture = "c", unit = "worker", start = 0, converged = 90, record_end = 90 },
    ]
  }
  assert {
    condition     = output.report.median_self_heal_s == 20
    error_message = "Task 2: self-heals of 10, 20 and 90 s have median 20 s (the mean, 40 s, is not the headline)."
  }
}
run "task2_no_self_heal_no_median" {
  command = plan
  variables {
    incidents = [
      { capture = "d", unit = "api", start = 0, record_end = 50 },
    ]
  }
  assert {
    condition     = output.report.median_self_heal_s == null
    error_message = "Task 2: with no self-closed incident there is no median."
  }
}
HCL
# A closed incident with a needs_human before converged was healed by a person.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_human_is_not_self" {
  command = plan
  assert {
    condition     = output.report.closed == 4 && output.report.self_healed == 3 && output.report.human_healed == 1
    error_message = "Task 3: of four closed incidents, three were healed by the reconciler and one by a person."
  }
}
HCL
# A new incident set replaces the report; the same set leaves it alone.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_first" {
  command = apply
}
run "task4_new_set_replaces_report" {
  command = apply
  variables {
    incidents = [
      { capture = "heal", unit = "api", start = 0, converged = 10, record_end = 10 },
      { capture = "liar", unit = "api", start = 0, converged = 30, record_end = 30 },
      { capture = "late", unit = "worker", start = 200, converged = 210, record_end = 210 },
    ]
  }
  assert {
    condition     = output.report_id != run.task4_first.report_id
    error_message = "Task 4: a new incident set is a new report, so the report record is replaced (new id)."
  }
}
run "task4_same_set_keeps_report" {
  command = apply
  variables {
    incidents = [
      { capture = "heal", unit = "api", start = 0, converged = 10, record_end = 10 },
      { capture = "liar", unit = "api", start = 0, converged = 30, record_end = 30 },
      { capture = "late", unit = "worker", start = 200, converged = 210, record_end = 210 },
    ]
  }
  assert {
    condition     = output.report_id == run.task4_new_set_replaces_report.report_id
    error_message = "Task 4: the same incident set leaves the report alone (same id)."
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
