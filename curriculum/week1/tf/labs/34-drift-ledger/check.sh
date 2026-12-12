#!/bin/sh
# Lab 34 (drift ledger: notice drift, replace on a new version, leave an outside note alone,
# hand a unit to a person after give_up_after failed repairs) checker.
# POSIX sh. Run from a starter/ or reference/ tree (scripts/ci_gate.py copies the tree and runs `sh check.sh`).
# It never writes into that tree: the .tf files are copied into a mktemp dir (removed by a trap), the graders
# are written there, and terraform runs under `env -i` with only PATH, LANG, a throwaway HOME and
# TF_IN_AUTOMATION=1. The only resource is the built-in terraform_data: no provider download, no cloud, no cost.
# Prints one `RESULT task<N> PASS|FAIL` line per task (with up to three detail lines on failure), then
# `RESULT 34-drift-ledger fix PASS|FAIL`; exit 0 PASS, 1 FAIL, 3 setup failure.
set -u
lab=34-drift-ledger
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 terraform "$@"; }
cd "$work/ws" || exit 3
# A new version replaces the unit's record; a replica change alone updates it in place.
cat > tests/task1.tftest.hcl <<'HCL'
run "task1_first" {
  command = apply
}
run "task1_new_version_replaces" {
  command = apply
  variables {
    desired = {
      base_s = 10, cap_s = 40, give_up_after = 5
      units = [
        { name = "api", version = "v3", replicas = 2 },
        { name = "worker", version = "v1", replicas = 1 },
      ]
    }
  }
  assert {
    condition     = output.unit_ids["api"] != run.task1_first.unit_ids["api"]
    error_message = "Task 1: api v2 -> v3 is a new deployment, so its record is replaced (new id)."
  }
}
run "task1_replicas_update_in_place" {
  command = apply
  variables {
    desired = {
      base_s = 10, cap_s = 40, give_up_after = 5
      units = [
        { name = "api", version = "v3", replicas = 3 },
        { name = "worker", version = "v1", replicas = 1 },
      ]
    }
  }
  assert {
    condition     = output.unit_ids["api"] == run.task1_new_version_replaces.unit_ids["api"]
    error_message = "Task 1: replicas 2 -> 3 alone updates the record in place (same id)."
  }
}
HCL
# The on-call note: written once, then never overwritten by Terraform.
cat > tests/task2.tftest.hcl <<'HCL'
run "task2_create_note" {
  command = apply
  variables {
    annotations = { api = "paged: on-call" }
  }
  assert {
    condition     = output.annotation["api"] == "paged: on-call"
    error_message = "Task 2: the note is written on creation."
  }
}
run "task2_note_left_alone" {
  command = apply
  variables {
    annotations = { api = "resolved" }
  }
  assert {
    condition     = output.annotation["api"] == "paged: on-call"
    error_message = "Task 2: once created, the note is ignored when planning updates (ignore_changes)."
  }
}
HCL
# Drift: a changed observation, and a unit that was not observed at all.
cat > tests/task3.tftest.hcl <<'HCL'
run "task3_replicas_drift" {
  command = plan
  variables {
    observed = {
      api    = { version = "v2", replicas = 1 }
      worker = { version = "v1", replicas = 1 }
    }
  }
  assert {
    condition     = join(",", output.drifted) == "api" && output.state["api"] == "repairing"
    error_message = "Task 3: api seen with 1 replica of 2 has drifted and is repairing."
  }
}
run "task3_unobserved_is_drift" {
  command = plan
  variables {
    observed = {
      api = { version = "v2", replicas = 2 }
    }
  }
  assert {
    condition     = join(",", output.drifted) == "worker" && output.state["worker"] == "repairing"
    error_message = "Task 3: worker was not observed at all, which is drift, not in_sync."
  }
}
HCL
# Hand-off: give_up_after failed repairs means a person; fewer means a capped backoff.
cat > tests/task4.tftest.hcl <<'HCL'
run "task4_give_up_after_reached" {
  command = plan
  variables {
    observed = {
      api    = { version = "v2", replicas = 0 }
      worker = { version = "v1", replicas = 1 }
    }
    failures = { api = 5 }
  }
  expect_failures = [terraform_data.needs_human_gate]
}
run "task4_backoff_capped" {
  command = plan
  variables {
    observed = {
      api    = { version = "v2", replicas = 0 }
      worker = { version = "v1", replicas = 1 }
    }
    failures = { api = 4 }
  }
  assert {
    condition     = output.state["api"] == "backing_off" && output.delay_s["api"] == 40
    error_message = "Task 4: four failures wait 10 x 2^3 = 80 s, capped at 40 s."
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
