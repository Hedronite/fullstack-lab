#!/bin/sh
# Lab 27 (canary steps: validation, the split, abort to stable, replace_triggered_by) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap), the graders
# are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 27-canary-steps-lifecycle-and-abort fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=27-canary-steps-lifecycle-and-abort
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
REL='variables {
  release = { version = "v2", stable = "v1" }
}'
printf '%s\n%s\n' "$REL" 'run "task1_steps_must_reach_100" {
  command = plan
  variables {
    steps = [10, 50]
  }
  expect_failures = [var.steps]
}' > tests/task1.tftest.hcl
printf '%s\n%s\n' "$REL" 'run "task2_split" {
  command = plan
  variables {
    step = 2
  }
  assert {
    condition     = output.split[0] == { step = 1, canary = 10, stable = 90 } && output.split[1].stable == 50 && output.split[2].stable == 0
    error_message = "Task 2: each step must give the stable version what the canary does not take (10 -> 90, 50 -> 50, 100 -> 0)."
  }
  assert {
    condition     = length(output.serving) == 2 && output.serving["v1"] == 50 && output.serving["v2"] == 50
    error_message = "Task 2: at step 2 the split is v1 50, v2 50."
  }
}' > tests/task2.tftest.hcl
printf '%s\n%s\n' "$REL" 'run "task3_abort_to_stable" {
  command = plan
  variables {
    step    = 2
    aborted = true
  }
  assert {
    condition     = length(output.serving) == 1 && output.serving["v1"] == 100
    error_message = "Task 3: an aborted rollout sends all traffic back to the stable version (v1 = 100), whatever step it reached."
  }
}' > tests/task3.tftest.hcl
printf '%s\n' 'run "first_release" {
  command = apply
  variables {
    release = { version = "v2", stable = "v1" }
  }
}
run "task4_new_release_new_slot" {
  command = apply
  variables {
    release = { version = "v3", stable = "v2" }
  }
  assert {
    condition     = output.canary_id != run.first_release.canary_id
    error_message = "Task 4: a new release must replace the canary slot (replace_triggered_by on the release record)."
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
