# Lab 22: worker pool, import, drift and workspace state

Terraform exam objectives exercised: **TFA-1** (reconcile drift with `ignore_changes`, adopt an existing
object with an `import` block) and **TFA-3** (read another stack's outputs from remote state, per workspace).
Written from scratch for Hedronite. Simulated: `mock_provider "aws"`, no credentials, no cloud calls, no cost.

## The situation

A worker pool runs in an Auto Scaling group. The network team keeps its state in an S3 backend with one
workspace per environment (`dev`, `prod`). The starter reads the wrong workspace, pins pasted subnet IDs, fights
an external scaling policy over `desired_capacity`, and has a queue that already exists in AWS but is not in
state.

## Tasks (edit `main.tf` in your staged copy)

1. **Remote state (TFA-3).**
   - (a) The `terraform_remote_state.network` data source must read the `prod` workspace (graded by the mock apply).
   - (b) `aws_autoscaling_group.workers.vpc_zone_identifier` must come from the remote state output
     `private_subnet_ids`, not pasted IDs (graded by the mock apply).
2. **Drift (TFA-1).** An external scaling policy changes `desired_capacity` all day. Add
   `lifecycle { ignore_changes = [desired_capacity] }` to `aws_autoscaling_group.workers` (static check).
3. **Import (TFA-1).** `aws_sqs_queue.jobs` already exists. Add an `import` block with
   `to = aws_sqs_queue.jobs` and `id` set to the queue URL given in the TODO (static check).
4. Not graded, think about it: what does `terraform plan -refresh-only` show if someone changes the queue's
   `visibility_timeout_seconds` in the console, and why does `ignore_changes` not hide that from a refresh-only plan?

Terraform 1.10.5 and hashicorp/aws 6.71.0 (offline mirror in the lab image). `starter/` and `reference/` ship a
`.terraform.lock.hcl` copied from lab 21.

## Stage and grade

```bash
curriculum/week1/tf/stage.sh ~/lab-workspaces/default/week1/tf 22
# edit ~/lab-workspaces/default/week1/tf/22-worker-pool-import-drift-and-workspace-state/main.tf
curriculum/week1/tf/grade.sh ~/lab-workspaces/default/week1/tf 22
```

```
RESULT 22-worker-pool-import-drift-and-workspace-state fix FAIL     # starter as staged
RESULT 22-worker-pool-import-drift-and-workspace-state fix PASS     # after tasks 1 to 3
```

## What the grader can and cannot see

The grader applies the configuration against the mock provider (with `override_data` for the remote state read) and
asserts tasks 1a and 1b. The `ignore_changes` rule and the `import` block are not observable in a mock apply on
empty state, so `check.sh` greps `main.tf` for them (tasks 2 and 3).

## CI gate

    ci_gate.py --runner docker --image hedronite/fullstack-lab-tf:1.10.5-aws curriculum/week1/tf/labs/22-worker-pool-import-drift-and-workspace-state

`sh ./ci-gate.sh [--write-committed-log] [log-file]` is the host/in-image equivalent (needs the `graders/` directory
two levels up, as in this repository).
