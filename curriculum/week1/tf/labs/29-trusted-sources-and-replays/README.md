# Lab 29: trusted sources and replays (policy validation, exact trust, one copy per reading, a good-only gate)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-2 (`for` expressions with `if` filters, grouping with `...`, `contains`, `startswith`,
`distinct`, `sort`, input variable validation) and TFA-1 (a `postcondition` gate checked in a test plan).

## Scenario

A canary (`v2`) is judged against its control (`v1`) from recorded readings, and every reading names the
`source` that reported it. Only readings from a source listed in `var.policy.trusted_sources` (default
`["edge-lb"]`, the load balancer) count: the canary's own agent reporting on itself is not evidence. A reading
with the same `ts`, `version` and `source` as another is a replay and counts once. `terraform_data.promotion_gate`
must stop the plan unless the trusted evidence says `good`. `starter/` plans, and is wrong in four ways.

## Tasks

1. `variable "policy"`: an empty `trusted_sources` list (every verdict would be `insufficient`) or one that names
   the canary or control version (a version vouching for itself) is accepted. Add a validation that refuses both.
2. `local.trusted`: a source is trusted when its name starts with a trusted name, so `edge-lb-v2-agent` passes
   as `edge-lb` and the canary's clean self-report outvotes the load balancer. Trust exact names only.
3. `local.unique`: a reading sent ten times is pooled ten times. Keep one copy per `ts`, `version`, `source`.
4. `terraform_data.promotion_gate`: an `insufficient` verdict lets the plan through. Only `good` may promote.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/29-trusted-sources-and-replays/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer.
