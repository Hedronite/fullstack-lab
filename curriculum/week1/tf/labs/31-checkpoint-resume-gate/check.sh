#!/bin/sh
# Lab 31 (checkpoint resume gate: a bounded policy, verified checks, finite losses, a resume gate) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap), the graders
# are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 31-checkpoint-resume-gate fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=31-checkpoint-resume-gate
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# The toy job: step k adds k*k to a running sum and reports a loss of 100/k (three decimals).
# Each check is the first 16 hex digits of sha256("step=<step>;sum=<sum>;loss=<loss>").
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_keep_one_refused" {
  command = plan
  variables {
    policy      = { keep = 1, max_rollbacks = 2 }
    checkpoints = [{ step = 6, sum = 91, loss = "16.667", check = "c1afb3d249b93cc2" }]
  }
  expect_failures = [var.policy]
}
run "task1_unbounded_rollbacks_refused" {
  command = plan
  variables {
    policy      = { keep = 3, max_rollbacks = 50 }
    checkpoints = [{ step = 6, sum = 91, loss = "16.667", check = "c1afb3d249b93cc2" }]
  }
  expect_failures = [var.policy]
}
HCL
# tampered: the newest checkpoint's sum was edited (140 -> 141) after its check was written.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_failed_check_set_aside" {
  command = plan
  variables {
    checkpoints = [
      { step = 5, sum = 55, loss = "20.000", check = "eeb3abaa8a9589d6" },
      { step = 6, sum = 91, loss = "16.667", check = "c1afb3d249b93cc2" },
      { step = 7, sum = 141, loss = "14.286", check = "690eef7727a99e83" },
    ]
  }
  assert {
    condition     = output.resume_from == 6 && output.verdict == "resume"
    error_message = "Task 2: step 7 fails its check, so the run resumes from step 6."
  }
  assert {
    condition     = length(output.set_aside) == 1 && output.set_aside[0].step == 7 && output.set_aside[0].reason == "checksum"
    error_message = "Task 2: step 7 is set aside with reason checksum."
  }
}
HCL
# diverged: steps 6 and 7 carry valid checks but losses of NaN and inf (as Rust prints them).
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_non_finite_losses_set_aside" {
  command = plan
  variables {
    checkpoints = [
      { step = 5, sum = 55, loss = "20.000", check = "eeb3abaa8a9589d6" },
      { step = 6, sum = 91, loss = "NaN", check = "45da7d478dafae5a" },
      { step = 7, sum = 140, loss = "inf", check = "944039f27e8a8183" },
    ]
  }
  assert {
    condition     = output.resume_from == 5 && output.verdict == "resume"
    error_message = "Task 3: a NaN or infinite loss is not finite, so the run resumes from step 5."
  }
  assert {
    condition     = length([for s in output.set_aside : s if s.reason == "loss_not_finite"]) == 2
    error_message = "Task 3: steps 6 and 7 are set aside with reason loss_not_finite."
  }
}
HCL
# The gate: a spent rollback budget or no good checkpoint stops the plan; a good resume plans.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_budget_spent_gives_up" {
  command = plan
  variables {
    rollbacks = 3
    checkpoints = [
      { step = 5, sum = 55, loss = "20.000", check = "eeb3abaa8a9589d6" },
      { step = 6, sum = 91, loss = "16.667", check = "c1afb3d249b93cc2" },
      { step = 7, sum = 140, loss = "14.286", check = "690eef7727a99e83" },
    ]
  }
  expect_failures = [terraform_data.resume_gate]
}
run "task4_none_good_stops" {
  command = plan
  variables {
    checkpoints = [
      { step = 6, sum = 91, loss = "NaN", check = "45da7d478dafae5a" },
      { step = 7, sum = 140, loss = "NaN", check = "426621950a22fd0c" },
    ]
  }
  expect_failures = [terraform_data.resume_gate]
}
run "task4_within_budget_resumes" {
  command = plan
  variables {
    rollbacks = 2
    checkpoints = [
      { step = 5, sum = 55, loss = "20.000", check = "eeb3abaa8a9589d6" },
      { step = 6, sum = 91, loss = "16.667", check = "c1afb3d249b93cc2" },
      { step = 7, sum = 140, loss = "14.286", check = "690eef7727a99e83" },
    ]
  }
  assert {
    condition     = output.verdict == "resume" && output.resume_from == 7
    error_message = "Task 4: two rollbacks with a budget of two still resume, from step 7."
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
