# Lab 27: canary steps (validation, the traffic split, abort to stable, `replace_triggered_by`)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-1 (lifecycle: `create_before_destroy`, `replace_triggered_by`; plan and apply in a test)
and TFA-2 (input variable validation, `for` expressions, conditional expressions).

## Scenario

A canary rollout moves traffic from `var.release.stable` to `var.release.version` in steps (`var.steps`,
default `[10, 50, 100]`). The root module publishes the split for every step and what is serving now, and keeps
a `terraform_data.canary` slot that must be rebuilt for every new release. `starter/` plans, and is wrong in
four ways.

## Tasks

1. `variable "steps"`: a list such as `[10, 50]` can never promote. Add a validation: the steps rise strictly
   from above 0 and end at exactly 100.
2. `local.split`: the stable version keeps what the canary does not take (10 -> 90, 50 -> 50, 100 -> 0).
3. `output "serving"`: `var.aborted` is ignored. An aborted rollout sends all traffic back to the stable
   version, whatever step it reached.
4. `terraform_data.canary`: its own arguments never change, so a new release keeps the old slot. Replace it
   whenever the release record changes.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/27-canary-steps-lifecycle-and-abort/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer.
