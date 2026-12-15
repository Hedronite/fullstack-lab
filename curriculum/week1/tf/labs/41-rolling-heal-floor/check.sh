#!/bin/sh
# Lab 41 (rolling heal floor: one scheduling pass of a rolling self-heal that keeps at least
# min_available replicas available, counts a replica as available only once it has been ready for
# min_ready_s, and replaces a replica already out of rotation without charging it as a new loss) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap),
# the graders are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 41-rolling-heal-floor fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=41-rolling-heal-floor
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# Layout: min_available is between 1 and replicas; replicas and min_available are whole; min_ready_s is not negative.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_floor_above_replicas_refused" {
  command = plan
  variables {
    layout = { replicas = 4, min_available = 5, min_ready_s = 10 }
  }
  expect_failures = [var.layout]
}
run "task1_zero_floor_refused" {
  command = plan
  variables {
    layout = { replicas = 4, min_available = 0, min_ready_s = 10 }
  }
  expect_failures = [var.layout]
}
run "task1_negative_min_ready_refused" {
  command = plan
  variables {
    layout = { replicas = 4, min_available = 3, min_ready_s = -1 }
  }
  expect_failures = [var.layout]
}
run "task1_fractional_replicas_refused" {
  command = plan
  variables {
    layout = { replicas = 4.5, min_available = 3, min_ready_s = 10 }
  }
  expect_failures = [var.layout]
}
run "task1_valid_layout_plans" {
  command = plan
  variables {
    layout = { replicas = 4, min_available = 4, min_ready_s = 0 }
    snapshot = {
      replicas = {
        web-0 = { state = "available", ready_for_s = 600 }
        web-1 = { state = "available", ready_for_s = 600 }
        web-2 = { state = "available", ready_for_s = 600 }
        web-3 = { state = "available", ready_for_s = 600 }
      }
      queue = []
    }
  }
  assert {
    condition     = output.available == 4 && length(output.plan) == 0
    error_message = "Task 1: a layout with min_available equal to replicas and min_ready_s 0 is valid and plans."
  }
}
HCL
# Availability: a replica is available only when it is ready and has been ready for at least min_ready_s.
# web-0 is ready_waiting (ready for 4 s of 10), web-3 has been ready for exactly 10 s and counts.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_ready_waiting_not_available" {
  command = plan
  variables {
    snapshot = {
      replicas = {
        web-0 = { state = "ready_waiting", ready_for_s = 4 }
        web-1 = { state = "available", ready_for_s = 600 }
        web-2 = { state = "available", ready_for_s = 600 }
        web-3 = { state = "available", ready_for_s = 10 }
      }
      queue = ["web-1", "web-2"]
    }
  }
  assert {
    condition     = output.available == 3
    error_message = "Task 2: web-0 is ready but still inside its min_ready_s wait, and web-3 has been ready for exactly 10 s, so 3 replicas are available."
  }
  assert {
    condition     = join(",", output.deferred) == "web-1,web-2" && length(output.replaced) == 0
    error_message = "Task 2: with 3 replicas available and a floor of 3, neither web-1 nor web-2 may be stopped."
  }
}
run "task2_waiting_replacement_counts_later" {
  command = plan
  variables {
    layout = { replicas = 3, min_available = 2, min_ready_s = 30 }
    snapshot = {
      replicas = {
        web-0 = { state = "ready_waiting", ready_for_s = 29 }
        web-1 = { state = "available", ready_for_s = 600 }
        web-2 = { state = "available", ready_for_s = 30 }
      }
      queue = ["web-1"]
    }
  }
  assert {
    condition     = output.available == 2 && join(",", output.deferred) == "web-1"
    error_message = "Task 2: with min_ready_s 30, web-0 (ready 29 s) is not available yet, so 2 are available and web-1 is deferred."
  }
}
HCL
# Out of rotation: stopping an unready or starting replica costs nothing, and a deferred replica
# does not block a later one that is already out of rotation. Five replicas with a floor of 3 keep
# these cases one above the floor, so they test the cost, not the >= boundary of task 4.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_unready_replacement_is_free" {
  command = plan
  variables {
    layout = { replicas = 5, min_available = 3, min_ready_s = 10 }
    snapshot = {
      replicas = {
        web-0 = { state = "available", ready_for_s = 600 }
        web-1 = { state = "available", ready_for_s = 600 }
        web-2 = { state = "available", ready_for_s = 600 }
        web-3 = { state = "available", ready_for_s = 600 }
        web-4 = { state = "unready", ready_for_s = 0 }
      }
      queue = ["web-4"]
    }
  }
  assert {
    condition     = output.available == 4
    error_message = "Task 3: web-4 is unready, so 4 of the 5 replicas are available."
  }
  assert {
    condition     = output.plan[0].available_after == 4 && output.plan[0].was == "unready" && output.available_after_pass == 4
    error_message = "Task 3: web-4 is unready, so stopping it costs no availability: available_after stays 4 and web-4 is replaced."
  }
}
run "task3_deferred_does_not_block_unready" {
  command = plan
  variables {
    layout = { replicas = 5, min_available = 3, min_ready_s = 10 }
    snapshot = {
      replicas = {
        web-0 = { state = "available", ready_for_s = 600 }
        web-1 = { state = "available", ready_for_s = 600 }
        web-2 = { state = "available", ready_for_s = 600 }
        web-3 = { state = "unready", ready_for_s = 0 }
        web-4 = { state = "unready", ready_for_s = 0 }
      }
      queue = ["web-0", "web-1", "web-3"]
    }
  }
  assert {
    condition     = output.available == 3 && output.plan[0].decision == "defer" && output.plan[1].decision == "defer" && output.plan[2].replica == "web-3" && output.plan[2].available_after == 3
    error_message = "Task 3: web-0 and web-1 are available and would leave 2, so both are deferred; the deferred pair does not block the unready web-3, whose available_after stays 3 and which is replaced."
  }
}
run "task3_starting_replacement_is_free" {
  command = plan
  variables {
    layout = { replicas = 5, min_available = 3, min_ready_s = 10 }
    snapshot = {
      replicas = {
        web-0 = { state = "starting", ready_for_s = 0 }
        web-1 = { state = "available", ready_for_s = 600 }
        web-2 = { state = "available", ready_for_s = 600 }
        web-3 = { state = "available", ready_for_s = 600 }
        web-4 = { state = "available", ready_for_s = 600 }
      }
      queue = ["web-1", "web-0"]
    }
  }
  assert {
    condition     = output.available == 4 && output.plan[1].was == "unready" && output.plan[1].available_after == 3
    error_message = "Task 3: web-1 is replaced (4 to 3); the starting web-0 is out of rotation, so replacing it keeps 3 available (available_after 3)."
  }
}
HCL
# The floor boundary: a replacement that leaves exactly min_available replicas available is allowed.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_rolling_default" {
  command = plan
  assert {
    condition     = join(",", output.replaced) == "web-0" && join(",", output.deferred) == "web-1,web-2" && output.available_after_pass == 3
    error_message = "Task 4: of three replace requests, web-0 is replaced (4 to 3, at the floor) and web-1 and web-2 are deferred."
  }
}
run "task4_single_request_at_floor" {
  command = plan
  variables {
    snapshot = {
      replicas = {
        web-0 = { state = "available", ready_for_s = 600 }
        web-1 = { state = "available", ready_for_s = 600 }
        web-2 = { state = "available", ready_for_s = 600 }
        web-3 = { state = "available", ready_for_s = 600 }
      }
      queue = ["web-2"]
    }
  }
  assert {
    condition     = join(",", output.replaced) == "web-2" && output.plan[0].available_after == 3
    error_message = "Task 4: replacing web-2 leaves exactly min_available 3 replicas available, which is allowed."
  }
}
run "task4_floor_equals_replicas" {
  command = plan
  variables {
    layout = { replicas = 2, min_available = 2, min_ready_s = 5 }
    snapshot = {
      replicas = {
        web-0 = { state = "available", ready_for_s = 50 }
        web-1 = { state = "available", ready_for_s = 50 }
      }
      queue = ["web-0"]
    }
  }
  assert {
    condition     = join(",", output.deferred) == "web-0" && output.available_after_pass == 2
    error_message = "Task 4: with a floor equal to replicas, stopping an available replica leaves 1, below 2, so it is deferred."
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
