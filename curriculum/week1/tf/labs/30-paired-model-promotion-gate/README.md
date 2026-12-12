# Lab 30: paired model promotion gate (policy validation, shared requests only, both wrong is not a loss, a good-only gate)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-2 (`for` expressions with `if` filters, grouping with `...`, `contains`, `keys`, `lookup`,
input variable validation) and TFA-1 (a `postcondition` gate checked in a test plan).

## Scenario

A candidate model (`m2`) answered a copy of live requests in shadow mode next to the serving model (`m1`), and
some requests have a label (the correct answer). The root module scores only the requests both models answered
and that carry a label, counts wins (only the candidate right) and losses (only the serving model right), and
keeps a `terraform_data.promotion_gate` that must stop the plan unless the verdict is `good`: bad when
`100*losses > 100*wins + max_regress_pct*paired`, insufficient below `min_items`. `starter/` plans, and is
wrong in four ways.

## Tasks

1. `variable "policy"`: a policy whose serving and candidate name the same model is accepted, and a model
   compared with itself can never lose. Add a validation that refuses it.
2. `local.scored`: every request the candidate answered is scored, and a missing serving answer (a log gap)
   counts as wrong, so the candidate collects wins it never earned. Score only requests both models answered.
3. `local.losses`: two different wrong answers count as a loss for the candidate. Both wrong is not a loss.
4. `terraform_data.promotion_gate`: an `insufficient` verdict lets the plan through. Only `good` may promote.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/30-paired-model-promotion-gate/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer.
