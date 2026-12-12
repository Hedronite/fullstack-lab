#!/bin/sh
# Lab 26 (worker chain module: grouping mode, for_each keys, merge order, rest-for-one dependents) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files and modules/ are copied into a mktemp dir (removed by a trap),
# the graders are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints `Task N: ...` per failed task, one `RESULT task<N> PASS|FAIL` line per task, then
# `RESULT 26-worker-chain-module-grouping-and-merge fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=26-worker-chain-module-grouping-and-merge
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
[ -d "$src/modules" ] && cp -R "$src/modules" "$work/ws/modules"
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# Task 1 uses two workers in one zone; tasks 2-4 use one zone each, so each task fails only for its own reason.
VARS1='variables {
  workers = [
    { name = "db", zone = "a" },
    { name = "indexer", zone = "b" },
    { name = "api", zone = "a", tags = { Owner = "search" } },
  ]
}'
VARS='variables {
  workers = [
    { name = "db", zone = "a" },
    { name = "indexer", zone = "b" },
    { name = "api", zone = "c", tags = { Owner = "search" } },
  ]
}'
printf '%s\n%s\n' "$VARS1" 'run "task1_grouping" {
  command = plan
  assert {
    condition     = output.by_zone["a"] == ["db", "api"] && output.by_zone["b"] == ["indexer"]
    error_message = "Task 1: by_zone must map each zone to a list of its workers in start order (a = [db, api])."
  }
}' > tests/task1.tftest.hcl
printf '%s\n%s\n' "$VARS" 'run "task2_keyed_by_name" {
  command = plan
  assert {
    condition     = can(module.worker["api"]) && length(module.worker) == 3
    error_message = "Task 2: module.worker must be keyed by worker name (module.worker[\"api\"])."
  }
}' > tests/task2.tftest.hcl
printf '%s\n%s\n' "$VARS" 'run "task3_own_tags_win" {
  command = apply
  assert {
    condition     = output.tags["api"]["Owner"] == "search" && output.tags["db"]["Owner"] == "platform" && output.tags["api"]["Strategy"] == "rest_for_one"
    error_message = "Task 3: a worker'"'"'s own tags must override the defaults (api Owner = search), and the defaults fill the rest."
  }
}' > tests/task3.tftest.hcl
printf '%s\n%s\n' "$VARS" 'run "task4_rest_for_one_dependents" {
  command = plan
  assert {
    condition     = output.dependents["db"] == ["indexer", "api"] && output.dependents["indexer"] == ["api"] && output.dependents["api"] == []
    error_message = "Task 4: dependents must list the workers after each one in start order (db -> [indexer, api], api -> [])."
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
    echo "$out" | grep -E "^Error:|Task [0-9]:|Duplicate object key" | head -3 | sed "s/^/  task$t detail: /"
  else
    echo "RESULT task$t PASS"
  fi
done
echo "RESULT $lab fix $r"
[ "$r" = PASS ]
