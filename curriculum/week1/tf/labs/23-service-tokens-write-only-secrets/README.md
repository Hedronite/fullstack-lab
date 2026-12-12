# Lab 23: service tokens and write-only secrets

Terraform exam objectives exercised: **TFA-2** (sensitive data: the `sensitive` mark, `nonsensitive()` where a
value is not actually secret, keeping secrets out of state with a write-only argument).
Written from scratch for Hedronite. Simulated: `mock_provider "aws"`, no credentials, no cloud calls, no cost.

## The situation

An internal platform keeps one Secrets Manager secret per service, fed from a map of API tokens. The starter
keeps the tokens in a variable with a default, hands them to `secret_string` (which Terraform stores in state in
plain text), and iterates the map directly.

## Tasks (edit `variables.tf` and `main.tf` in your staged copy)

1. **Sensitive input (TFA-2).** Mark `var.service_tokens` `sensitive = true` (graded by the mock apply) and remove
   its default so the value has to come from outside the code (static check).
2. **for_each over the names only (TFA-2).** A sensitive value cannot be a `for_each` argument. The service names
   are not secret: iterate over `nonsensitive(toset(keys(var.service_tokens)))` in both resources (graded: one
   secret per service name).
3. **Keep tokens out of state (TFA-2).** In `aws_secretsmanager_secret_version.svc` replace `secret_string` with
   the write-only argument `secret_string_wo` (token looked up with `var.service_tokens[each.key]`) and add
   `secret_string_wo_version = 1` (the mock apply checks `secret_string` is unset; the version argument is a
   static check).
4. Not graded, think about it: Terraform does not store a write-only value, so how do you make the next apply
   send a rotated token, and why does `terraform apply -refresh-only` not do it?

`reference/` is the worked answer. Do not open it until you are done.

## Versions

Terraform `>= 1.11` (write-only arguments) and `hashicorp/aws = 6.71.0` (pinned by the shipped
`.terraform.lock.hcl`). Labs 01 to 22 pin Terraform 1.10.x in the lab image
`hedronite/fullstack-lab-tf:1.10.5-aws`; **that image cannot run this lab**. It needs an image with Terraform
1.11 or later, which has not been built, so this lab was run on a host Terraform only (see `lab-ref.md`).

## Stage and grade

```bash
curriculum/week1/tf/stage.sh ~/lab-workspaces/default/week1/tf 23
# edit .../23-service-tokens-write-only-secrets/{main,variables}.tf
curriculum/week1/tf/grade.sh ~/lab-workspaces/default/week1/tf 23
```

```
RESULT 23-service-tokens-write-only-secrets fix FAIL     # starter as staged
RESULT 23-service-tokens-write-only-secrets fix PASS     # after tasks 1 to 3
```

## What the grader can and cannot see

The grader applies the configuration against the mock provider and asserts the sensitive mark (task 1), one secret
per service name (task 2) and `secret_string` unset on each version (task 3). A variable default and the
`secret_string_wo_version` argument are not visible in a mock apply, so `check.sh` checks them on the `.tf` text
(comments stripped). Whether a write-only value is really absent from a real state file needs a real apply and is
not simulated here.

## CI gate

    ci_gate.py --runner local --log lab-ci-gate.log curriculum/week1/tf/labs/23-service-tokens-write-only-secrets

`sh ./ci-gate.sh [--write-committed-log] [log-file]` is the host equivalent (needs the `graders/` directory two
levels up, as in this repository).
