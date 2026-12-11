#!/bin/sh
# Lab 30 (paired model promotion gate: policy validation, shared requests only, both wrong is not a loss, a good-only gate) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap), the graders
# are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 30-paired-model-promotion-gate fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=30-paired-model-promotion-gate
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# Answers recorded in shadow mode (both models mixed) and labels; min_items is 4 in these tests.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_same_model_refused" {
  command = plan
  variables {
    policy = { serving = "m2", candidate = "m2", max_regress_pct = 1, min_items = 4 }
    predictions = [
      { id = "c1", model = "m1", answer = "spam" }, { id = "c1", model = "m2", answer = "spam" },
      { id = "c2", model = "m1", answer = "spam" }, { id = "c2", model = "m2", answer = "spam" },
      { id = "c3", model = "m1", answer = "spam" }, { id = "c3", model = "m2", answer = "spam" },
      { id = "c4", model = "m1", answer = "spam" }, { id = "c4", model = "m2", answer = "spam" },
      { id = "c5", model = "m1", answer = "spam" }, { id = "c5", model = "m2", answer = "spam" },
      { id = "c6", model = "m1", answer = "spam" }, { id = "c6", model = "m2", answer = "spam" },
    ]
    labels = { c1 = "spam", c2 = "spam", c3 = "spam", c4 = "spam", c5 = "spam", c6 = "spam" }
  }
  expect_failures = [var.policy]
}
HCL
# log_gap: the serving model's answers for r06..r10 were lost; the candidate answered all ten.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_shared_requests_only" {
  command = plan
  variables {
    policy = { serving = "m1", candidate = "m2", max_regress_pct = 1, min_items = 4 }
    predictions = [
      { id = "r01", model = "m1", answer = "spam" }, { id = "r01", model = "m2", answer = "ham" },
      { id = "r02", model = "m1", answer = "spam" }, { id = "r02", model = "m2", answer = "spam" },
      { id = "r03", model = "m1", answer = "spam" }, { id = "r03", model = "m2", answer = "spam" },
      { id = "r04", model = "m1", answer = "spam" }, { id = "r04", model = "m2", answer = "spam" },
      { id = "r05", model = "m1", answer = "spam" }, { id = "r05", model = "m2", answer = "spam" },
      { id = "r06", model = "m2", answer = "spam" }, { id = "r07", model = "m2", answer = "spam" },
      { id = "r08", model = "m2", answer = "spam" }, { id = "r09", model = "m2", answer = "spam" },
      { id = "r10", model = "m2", answer = "spam" },
    ]
    labels = { r01 = "spam", r02 = "spam", r03 = "spam", r04 = "spam", r05 = "spam", r06 = "spam", r07 = "spam", r08 = "spam", r09 = "spam", r10 = "spam" }
  }
  expect_failures = [terraform_data.promotion_gate]
  assert {
    condition     = output.pairs.paired == 5 && output.pairs.wins == 0 && output.pairs.losses == 1
    error_message = "Task 2: only the 5 requests both models answered are scored: 0 wins, 1 loss."
  }
}
HCL
# bothwrong: two hard requests labelled promo; serving says spam, the candidate says ham.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_both_wrong_is_not_a_loss" {
  command = plan
  variables {
    policy = { serving = "m1", candidate = "m2", max_regress_pct = 1, min_items = 4 }
    predictions = [
      { id = "h1", model = "m1", answer = "spam" }, { id = "h1", model = "m2", answer = "ham" },
      { id = "h2", model = "m1", answer = "spam" }, { id = "h2", model = "m2", answer = "ham" },
      { id = "h3", model = "m1", answer = "spam" }, { id = "h3", model = "m2", answer = "spam" },
      { id = "h4", model = "m1", answer = "spam" }, { id = "h4", model = "m2", answer = "spam" },
      { id = "h5", model = "m1", answer = "spam" }, { id = "h5", model = "m2", answer = "spam" },
    ]
    labels = { h1 = "promo", h2 = "promo", h3 = "spam", h4 = "spam", h5 = "spam" }
  }
  assert {
    condition     = output.pairs.wins == 0 && output.pairs.losses == 0 && output.verdict == "good"
    error_message = "Task 3: two different wrong answers are both wrong, not a loss: 0 wins, 0 losses, verdict good."
  }
}
HCL
# insufficient: only three shared, labelled requests (min_items 4) must not promote.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_insufficient_stops_the_plan" {
  command = plan
  variables {
    policy = { serving = "m1", candidate = "m2", max_regress_pct = 1, min_items = 4 }
    predictions = [
      { id = "u1", model = "m1", answer = "ham" }, { id = "u1", model = "m2", answer = "ham" },
      { id = "u2", model = "m1", answer = "ham" }, { id = "u2", model = "m2", answer = "ham" },
      { id = "u3", model = "m1", answer = "ham" }, { id = "u3", model = "m2", answer = "ham" },
    ]
    labels = { u1 = "ham", u2 = "ham", u3 = "ham" }
  }
  expect_failures = [terraform_data.promotion_gate]
}
run "task4_good_candidate_plans" {
  command = plan
  variables {
    policy = { serving = "m1", candidate = "m2", max_regress_pct = 1, min_items = 4 }
    predictions = [
      { id = "c1", model = "m1", answer = "spam" }, { id = "c1", model = "m2", answer = "spam" },
      { id = "c2", model = "m1", answer = "spam" }, { id = "c2", model = "m2", answer = "spam" },
      { id = "c3", model = "m1", answer = "spam" }, { id = "c3", model = "m2", answer = "spam" },
      { id = "c4", model = "m1", answer = "spam" }, { id = "c4", model = "m2", answer = "spam" },
      { id = "c5", model = "m1", answer = "spam" }, { id = "c5", model = "m2", answer = "spam" },
      { id = "c6", model = "m1", answer = "spam" }, { id = "c6", model = "m2", answer = "spam" },
    ]
    labels = { c1 = "spam", c2 = "spam", c3 = "spam", c4 = "spam", c5 = "spam", c6 = "spam" }
  }
  assert {
    condition     = output.verdict == "good"
    error_message = "Task 4: a candidate that holds up on enough shared requests must still plan (verdict good)."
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
