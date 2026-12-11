#!/bin/sh
# Lab 22 (worker pool: import, drift and workspace state) checker, POSIX sh (the lab image has no bash).
# Run it from a starter/ or reference/ tree (scripts/ci_gate.py copies it into a clean copy
# and runs `sh check.sh`). It never writes into that tree: the .tf files and the lock file are
# copied into a mktemp work dir (removed by a trap on EXIT/INT/TERM), the grader is staged
# there, and terraform runs through `env -i` with only PATH, LANG, a throwaway HOME,
# TF_IN_AUTOMATION=1 and TF_CLI_CONFIG_FILE. No AWS_*, TF_* or HOME from the caller reaches it.
# TF_CLI_CONFIG_FILE = $CI_GATE_TF_CLI_CONFIG if set (pass a provider-mirror-only file),
# else a generated mirror-only config when /opt/tf-mirror exists (the lab image), else /dev/null.
# The grader below is a byte-for-byte copy of graders/22-worker-pool-import-drift-and-workspace-state/
# hedronite_grader.tftest.hcl (ci_gate copies only this file); ci-gate.sh fails on drift.
# Also greps main.tf (ignore_changes, task 2; import block, task 3).
# Prints `RESULT 22-worker-pool-import-drift-and-workspace-state fix PASS|FAIL`; exit 0 PASS, 1 grader FAIL,
# 3 setup/init failure (no RESULT line, so a crash never counts as the expected FAIL).
set -u
lab=22-worker-pool-import-drift-and-workspace-state
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
[ -f "$src/.terraform.lock.hcl" ] && cp "$src/.terraform.lock.hcl" "$work/ws/"
if [ -n "${CI_GATE_TF_CLI_CONFIG:-}" ]; then cfg=$CI_GATE_TF_CLI_CONFIG
elif [ -d /opt/tf-mirror ]; then
  cfg=$work/mirror.tfrc
  printf 'provider_installation {\n  filesystem_mirror {\n    path = "/opt/tf-mirror"\n  }\n}\n' > "$cfg"
else cfg=/dev/null; fi
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 TF_CLI_CONFIG_FILE="$cfg" terraform "$@"; }
cd "$work/ws" || exit 3
cat > tests/hedronite_grader.tftest.hcl <<'HEDRONITE_GRADER_EOF'
# Hedronite lab 22 (worker pool: import, drift and workspace state) grader.
# Offline by construction: mock_provider means no cloud credentials, no cloud calls, no cost.
# Needs Terraform >= 1.7 for mock_provider and override_data; the lab pins 1.10.5 (the lab image).
#
# The run applies the configuration against the mock provider and checks that the worker subnets
# come from the network remote state (task 1b) and that the remote state read targets the prod
# workspace (task 1a). The remote state read is replaced by override_data, so no backend is
# contacted. The ignore_changes rule (task 2) and the import block (task 3) are not observable in
# a mock apply on empty state, so check.sh checks them statically on the .tf text.

mock_provider "aws" {}

override_data {
  target = data.terraform_remote_state.network
  values = {
    outputs = {
      private_subnet_ids = ["subnet-0aaa1111bbbb2222c", "subnet-0ddd3333eeee4444f"]
    }
  }
}

# The mock provider generates random strings for computed attributes. The launch template id must
# look like a real one for the Auto Scaling group's validation, and the queue is an import target:
# Terraform refuses to import into a mock provider unless the resource is overridden.
override_resource {
  target = aws_launch_template.worker
  values = {
    id = "lt-0123456789abcdef0"
  }
}

override_resource {
  target = aws_sqs_queue.jobs
  values = {
    id  = "https://sqs.us-east-1.amazonaws.com/123456789012/hx-lab22-jobs"
    arn = "arn:aws:sqs:us-east-1:123456789012:hx-lab22-jobs"
  }
}

run "workers_use_prod_network_subnets" {
  command = apply

  assert {
    condition     = data.terraform_remote_state.network.workspace == "prod"
    error_message = "Task 1a: the terraform_remote_state data source must read the prod workspace."
  }

  assert {
    condition     = aws_autoscaling_group.workers.vpc_zone_identifier == toset(["subnet-0aaa1111bbbb2222c", "subnet-0ddd3333eeee4444f"])
    error_message = "Task 1b: vpc_zone_identifier must come from the network remote state output private_subnet_ids, not pasted IDs."
  }
}
HEDRONITE_GRADER_EOF
if ! tf init -backend=false -input=false -lockfile=readonly -no-color >/dev/null; then
  echo "check.sh: terraform init failed (providers not available offline?); no verdict" >&2
  exit 3
fi
# Tasks 2 and 3 are not visible to the mock apply, so they are checked statically
# on the .tf text. Every failure prints its task message; the grader still runs.
static=0
if ! awk '/^resource "aws_autoscaling_group" "workers"/{f=1} f&&/ignore_changes[[:space:]]*=[[:space:]]*\[[[:space:]]*desired_capacity[[:space:]]*\]/{ok=1} f&&/^}/{f=0} END{exit !ok}' main.tf; then
  echo "Task 2: aws_autoscaling_group.workers has no lifecycle { ignore_changes = [desired_capacity] }."
  static=1
fi
if ! awk '/^import[[:space:]]*\{/{f=1} f&&/to[[:space:]]*=[[:space:]]*aws_sqs_queue\.jobs[[:space:]]*$/{a=1} f&&/id[[:space:]]*=[[:space:]]*"https:\/\/sqs\.us-east-1\.amazonaws\.com\/123456789012\/hx-lab22-jobs"/{b=1} END{exit !(a&&b)}' main.tf; then
  echo "Task 3: no import block for aws_sqs_queue.jobs with the existing queue URL as its id."
  static=1
fi
if tf test -no-color -filter=tests/hedronite_grader.tftest.hcl && [ "$static" -eq 0 ]; then r=PASS; else r=FAIL; fi
echo "RESULT $lab fix $r"
[ "$r" = PASS ]
