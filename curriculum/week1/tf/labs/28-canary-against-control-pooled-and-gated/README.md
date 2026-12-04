# Lab 28: canary against control (policy validation, the same window, thin readings, a postcondition gate)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-1 (custom conditions: a `postcondition` in a resource `lifecycle` block; input variable
validation; plan in a test) and TFA-2 (`for` expressions with `if` filters, splat, `sum`, conditional expressions).

## Scenario

A canary (`var.policy.canary`, default `v2`) is judged against its control (`v1`) from readings a monitoring
system recorded, both versions mixed in one list. The root module pools each version as total errors over total
requests, prints a verdict (`good`, `bad` or `insufficient`), and keeps a `terraform_data.promotion_gate` that
must stop the plan while the canary is worse than its control by more than `max_excess_pct` points. `starter/`
plans, and is wrong in four ways.

## Tasks

1. `variable "policy"`: a policy whose canary and control are the same version is accepted, and a version
   compared with itself always looks fine. Add a validation that refuses it.
2. `local.control`: every control reading is pooled, including the quiet ones from before the canary started.
   Keep only control readings inside the canary's window (its first to last reading time).
3. `local.c_used` / `local.k_used`: a reading under `min_requests` is pooled like any other, so one 10-request
   reading that failed entirely flips the verdict. Leave thin readings out (and an empty pool is `insufficient`).
4. `terraform_data.promotion_gate`: nothing stops a plan while the verdict is `bad`. Add a `postcondition`.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/28-canary-against-control-pooled-and-gated/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer.
