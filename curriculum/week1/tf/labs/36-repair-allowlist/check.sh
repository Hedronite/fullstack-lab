#!/bin/sh
# Lab 36 (repair allowlist: a repair request becomes a command only if the policy lists its unit exactly and its
# action, the command is an argument vector, never a shell string, and the policy itself refuses a shell) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap), the graders
# are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Nothing is executed: the argv is data in a plan. Prints one `RESULT task<N> PASS|FAIL` line per task (with up
# to three detail lines on failure), then `RESULT 36-repair-allowlist fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=36-repair-allowlist
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# A unit is acted on only if it equals a listed name exactly; a forged newline cannot add a summary line.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_exact_unit_match" {
  command = plan
  assert {
    condition     = join(",", [for d in output.refused : tostring(d.ts) if d.reason == "unit_not_listed"]) == "30,40,80"
    error_message = "Task 1: 'api; touch /tmp/pwned' (ts 30), 'api-canary' (ts 40) and the forged name (ts 80) are not listed units."
  }
  assert {
    condition     = length([for l in output.lines : l if startswith(l, "summary:")]) == 1 && !contains(output.lines, "summary: accepted 9 refused 0")
    error_message = "Task 1: exactly one summary line; a newline in a refused name must not forge another."
  }
}
HCL
# Only listed actions run; anything else is refused with action_not_allowed.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_action_allowlist" {
  command = plan
  variables {
    requests = [
      { ts = 60, unit = "worker", action = "exec" },
      { ts = 70, unit = "api", action = "rollback" },
    ]
  }
  assert {
    condition     = length(output.refused) == 1 && output.refused[0].ts == 60 && output.refused[0].reason == "action_not_allowed"
    error_message = "Task 2: 'exec' is not a listed action, so the worker request is refused with action_not_allowed."
  }
  assert {
    condition     = join(",", [for a in output.accepted : tostring(a.ts)]) == "70"
    error_message = "Task 2: only the api rollback (ts 70) is accepted."
  }
}
HCL
# The command is an argument vector [program, action, unit]; an escaped unit name reaches the program unchanged.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_argv_not_shell" {
  command = plan
  variables {
    requests = [
      { ts = 0, unit = "api", action = "restart" },
      { ts = 50, unit = "mnt-data\\x2dold.mount", action = "restart" },
    ]
  }
  assert {
    condition     = jsonencode(output.accepted[0].argv) == jsonencode(["healctl", "restart", "api"])
    error_message = "Task 3: the api restart is the vector [healctl, restart, api], not a string for sh -c."
  }
  assert {
    condition     = length(output.accepted) == 2 && output.accepted[1].argv[2] == "mnt-data\\x2dold.mount" && length(output.accepted[1].argv) == 3
    error_message = "Task 3: the escaped unit name is the third argument, backslash and all."
  }
}
HCL
# The policy itself refuses a shell as the program and an empty allowlist.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_shell_program_refused" {
  command = plan
  variables {
    policy = { program = "/bin/sh", actions = ["restart"], units = ["api"] }
  }
  expect_failures = [var.policy]
}
run "task4_empty_units_refused" {
  command = plan
  variables {
    policy = { program = "healctl", actions = ["restart"], units = [] }
  }
  expect_failures = [var.policy]
}
run "task4_listed_policy_ok" {
  command = plan
  assert {
    condition     = output.summary.accepted + output.summary.refused == 8
    error_message = "Task 4: the default policy is valid and every request gets a decision."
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
