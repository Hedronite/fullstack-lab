#!/bin/sh
# Lab 40 in-lab gate: reference PASS, starter FAIL, and each single-edit mutant of the reference
# fails on its own task only. Runs check.sh on copies in a mktemp dir; never writes into the lab.
set -u
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-gate.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
fails=0
run() { # name tree
  cp -R "$2" "$work/$1" && cp "$here/check.sh" "$work/$1/"
  (cd "$work/$1" && sh check.sh > "$work/$1.out" 2>&1); echo $?
}
rc=$(run reference "$here/reference")
if [ "$rc" = 0 ]; then echo "reference: PASS"; else echo "reference: FAIL"; cat "$work/reference.out"; fails=$((fails+1)); fi
rc=$(run starter "$here/starter")
if [ "$rc" != 0 ] && grep -q "^RESULT .* fix FAIL" "$work/starter.out"; then echo "starter: FAIL (as expected)"; sed "s/^/  /" "$work/starter.out"; else echo "starter: did not FAIL as expected"; cat "$work/starter.out"; fails=$((fails+1)); fi
# mutants: name | task expected to fail | file | old | new
mut() {
  name=$1; task=$2; file=$3; old=$4; new=$5
  rm -rf "$work/m-$name"; cp -R "$here/reference" "$work/m-$name"
  python3 - "$work/m-$name/$file" "$old" "$new" <<'PY'
import sys
p, old, new = sys.argv[1:]
t = open(p).read()
if old not in t:
    sys.exit("mutant pattern not found: " + old)
open(p, "w").write(t.replace(old, new, 1))
PY
  [ $? -eq 0 ] || { echo "mutant $name: could not apply"; fails=$((fails+1)); return; }
  cp "$here/check.sh" "$work/m-$name/"
  (cd "$work/m-$name" && sh check.sh > "$work/m-$name.out" 2>&1)
  got=$(grep "^RESULT task.* FAIL" "$work/m-$name.out" | awk '{print $2}' | tr '\n' ' ')
  if [ "$got" = "$task " ]; then echo "mutant $name: FAIL on $task only (ok)"; else echo "mutant $name: failed on [$got], expected only $task"; fails=$((fails+1)); fi
}
M=modules/watchdog/main.tf
mut sum_timeout        task2 $M "var.period_s * var.failure_threshold" "var.period_s + var.failure_threshold"
mut no_grace           task3 $M 'var.phase == "starting" ? var.startup_grace_s : local.liveness_timeout_s' 'local.liveness_timeout_s'
mut strict_boundary    task4 $M "var.silent_s >= local.deadline_s" "var.silent_s > local.deadline_s"
mut no_validation      task1 variables.tf "var.layout.startup_grace_s > var.layout.period_s * var.layout.failure_threshold" "true"
mut grace_ge           task1 variables.tf "var.layout.startup_grace_s > var.layout.period_s * var.layout.failure_threshold" "var.layout.startup_grace_s >= var.layout.period_s * var.layout.failure_threshold"
mut zero_period_ok     task1 variables.tf "var.layout.period_s >= 1 && " ""
if [ "$fails" = 0 ]; then echo "GATE OK"; exit 0; fi
echo "GATE NOT OK ($fails)"; exit 1
