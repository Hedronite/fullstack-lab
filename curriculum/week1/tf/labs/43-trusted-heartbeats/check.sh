#!/bin/sh
# Lab 43 (trusted heartbeats: which recorded heartbeats the watchdog believed, judged tag first,
# then current instance, then worker running, then fresh seq; worker keys kept out of output) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap),
# the graders are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# No real keys: the layout keys are lab fixtures, and no tag is computed here (tag_ok is recorded input).
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 43-trusted-heartbeats fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=43-trusted-heartbeats
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3

# Task 1: the layout that holds the worker keys is sensitive, and malformed heartbeats and a
# layout that lists a worker twice are refused.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_negative_ts_refused" {
  command = plan
  variables {
    heartbeats = [{ ts = -1, worker = "api", instance = "api-2", seq = 1, last_seq = 0, tag_ok = true, current = true, running = true }]
  }
  expect_failures = [var.heartbeats]
}
run "task1_seq_zero_refused" {
  command = plan
  variables {
    heartbeats = [{ ts = 5, worker = "api", instance = "api-2", seq = 0, last_seq = 0, tag_ok = true, current = true, running = true }]
  }
  expect_failures = [var.heartbeats]
}
run "task1_negative_last_seq_refused" {
  command = plan
  variables {
    heartbeats = [{ ts = 5, worker = "api", instance = "api-2", seq = 1, last_seq = -2, tag_ok = true, current = true, running = true }]
  }
  expect_failures = [var.heartbeats]
}
run "task1_fractional_seq_refused" {
  command = plan
  variables {
    heartbeats = [{ ts = 5, worker = "api", instance = "api-2", seq = 1.5, last_seq = 0, tag_ok = true, current = true, running = true }]
  }
  expect_failures = [var.heartbeats]
}
run "task1_duplicate_worker_refused" {
  command = plan
  variables {
    layout = {
      timeout_s = 30
      workers = [
        { name = "api", instance = "api-2", key = "lab-key-api-7f3a" },
        { name = "api", instance = "api-3", key = "lab-key-api-0000" },
      ]
    }
  }
  expect_failures = [var.layout]
}
run "task1_valid_input_and_sensitive_layout" {
  command = plan
  variables {
    heartbeats = [
      { ts = 0, worker = "api", instance = "api-2", seq = 1, last_seq = 0, tag_ok = true, current = true, running = true },
      { ts = 5, worker = "worker", instance = "worker-1", seq = 3, last_seq = 2, tag_ok = true, current = true, running = true },
    ]
  }
  assert {
    condition     = join(",", output.heartbeats) == join(",", ["accept ts=0 worker=api instance=api-2 seq=1", "accept ts=5 worker=worker instance=worker-1 seq=3"])
    error_message = "Task 1: ts 0, seq 1 and a seq above last_seq are valid, and both heartbeats are accepted."
  }
  assert {
    condition     = issensitive(var.layout)
    error_message = "Task 1: variable layout holds the worker keys and must be declared sensitive = true."
  }
}
HCL

# Task 2: the tag is checked first, so a heartbeat whose tag does not verify is bad_tag even when
# it also names an instance that is not current.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_default_bad_tag_from_old_instance" {
  command = plan
  assert {
    condition     = output.heartbeats[4] == "reject ts=30 worker=api instance=api-1 seq=3 reason=bad_tag"
    error_message = "Task 2: the heartbeat at 30 has a tag that does not verify and names api-1, which is not current; the tag is checked first, so the reason is bad_tag."
  }
  assert {
    condition     = output.summary.by_reason.bad_tag == 2 && output.summary.by_reason.wrong_instance == 1
    error_message = "Task 2: two heartbeats are rejected as bad_tag (at 25 and at 30) and one as wrong_instance (at 20)."
  }
}
run "task2_bad_tag_beats_not_running_and_replay" {
  command = plan
  variables {
    heartbeats = [
      { ts = 8, worker = "worker", instance = "worker-0", seq = 1, last_seq = 4, tag_ok = false, current = false, running = false },
      { ts = 9, worker = "api", instance = "api-1", seq = 7, last_seq = 3, tag_ok = true, current = false, running = true },
    ]
  }
  assert {
    condition     = output.heartbeats[0] == "reject ts=8 worker=worker instance=worker-0 seq=1 reason=bad_tag"
    error_message = "Task 2: a heartbeat that fails the tag, names an old instance, comes from a worker that is down and repeats a seq is reported as bad_tag."
  }
  assert {
    condition     = output.heartbeats[1] == "reject ts=9 worker=api instance=api-1 seq=7 reason=wrong_instance"
    error_message = "Task 2: a heartbeat with a valid tag from an instance that is not current is wrong_instance."
  }
}
HCL

# Task 3: a seq equal to the last accepted seq is a replay; only a higher seq is fresh.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_equal_seq_is_replay" {
  command = plan
  assert {
    condition     = output.heartbeats[5] == "reject ts=35 worker=api instance=api-2 seq=1 reason=replayed"
    error_message = "Task 3: the heartbeat at 35 repeats seq 1, the last accepted seq, so it is replayed, not accepted."
  }
  assert {
    condition     = output.summary.accepted == 3 && output.summary.rejected == 5 && output.summary.by_reason.replayed == 1
    error_message = "Task 3: with the default record, 3 heartbeats are accepted and 5 rejected, one of them replayed."
  }
}
run "task3_lower_and_higher_seq" {
  command = plan
  variables {
    heartbeats = [
      { ts = 50, worker = "api", instance = "api-2", seq = 2, last_seq = 5, tag_ok = true, current = true, running = true },
      { ts = 55, worker = "api", instance = "api-2", seq = 6, last_seq = 5, tag_ok = true, current = true, running = true },
      { ts = 60, worker = "worker", instance = "worker-1", seq = 1, last_seq = 0, tag_ok = true, current = true, running = false },
    ]
  }
  assert {
    condition     = output.heartbeats[0] == "reject ts=50 worker=api instance=api-2 seq=2 reason=replayed"
    error_message = "Task 3: a seq lower than the last accepted seq is replayed."
  }
  assert {
    condition     = output.heartbeats[1] == "accept ts=55 worker=api instance=api-2 seq=6" && output.heartbeats[2] == "reject ts=60 worker=worker instance=worker-1 seq=1 reason=not_running"
    error_message = "Task 3: seq 6 after last_seq 5 is fresh and accepted; a heartbeat for a worker that is not running is not_running."
  }
}
HCL

# Task 4: the worker keys are not exported; only each key's length is reported.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_keys_not_exported" {
  command = apply
  assert {
    condition     = output.key_lengths == { api = 16, worker = 19 }
    error_message = "Task 4: output key_lengths must report the length of each worker key (api 16, worker 19)."
  }
  assert {
    condition     = !strcontains(jsonencode(terraform_data.verdicts.output), "lab-key")
    error_message = "Task 4: the stored verdict record must not contain a worker key."
  }
  assert {
    condition     = output.summary.heartbeats == 8 && output.summary.accepted + output.summary.rejected == 8
    error_message = "Task 4: accepted + rejected must equal the 8 recorded heartbeats."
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
    r=FAIL; echo "RESULT task$t FAIL" >> "$work/results"
    echo "$out" | grep -E "^Error:|Task [0-9]:|Missing expected failure|Unsupported|Invalid" | head -3 | sed "s/^/  task$t detail: /" >> "$work/results"
  else
    echo "RESULT task$t PASS" >> "$work/results"
  fi
  rm -f "$work/ws/terraform.tfstate" "$work/ws/terraform.tfstate.backup"
done
# Task 4 also fails if any output publishes a worker key in clear.
if tf apply -auto-approve -no-color >/dev/null 2>&1 && tf output -json -no-color 2>/dev/null | grep -q "lab-key"; then
  if grep -q "^RESULT task4 PASS" "$work/results" 2>/dev/null; then
    sed -i.bak "s/^RESULT task4 PASS/RESULT task4 FAIL/" "$work/results" && rm -f "$work/results.bak"
  fi
  echo "  task4 detail: an output publishes a worker key in clear" >> "$work/leak"
  r=FAIL
fi
cat "$work/results"
[ -f "$work/leak" ] && cat "$work/leak"
echo "RESULT $lab fix $r"
[ "$r" = PASS ]
