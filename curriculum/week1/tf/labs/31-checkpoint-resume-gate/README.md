# Lab 31: checkpoint resume gate (a bounded policy, verified checks, finite losses, a resume gate)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-2 (`for` expressions with `if` filters, `contains`, `can`, `try`, `sha256`, `substr`,
input variable validation) and TFA-1 (a `postcondition` gate checked in a test plan).

## Scenario

A toy training job writes a checkpoint after every step: the step number, a running sum (step k adds k*k), the
loss it printed (100/k with three decimals, or `NaN` / `inf` when the step diverged) and a check, the first 16
hex digits of `sha256("step=<step>;sum=<sum>;loss=<loss>")`. Before the job resumes, this root module decides
where it may resume from. A checkpoint is good only if its check matches and its loss is a finite number; the
run resumes from the newest good one and names every other one with a reason (`checksum`, `loss_not_finite`).
`terraform_data.resume_gate` must stop the plan when no good checkpoint is left (`no_good_checkpoint`) or the
run has already rolled back more often than the policy allows (`gave_up`). `starter/` plans, and is wrong in
four ways.

## Tasks

1. `variable "policy"`: any `keep` and any `max_rollbacks` are accepted, so one kept version (nothing to roll
   back to) or a rollback budget of 50 passes. Refuse `keep` below 2 and `max_rollbacks` outside 0 to 5,
   whole numbers only.
2. `local.verified`: every checkpoint is trusted as written, so one whose sum was edited after its check was
   written is resumed from. Keep only checkpoints whose check matches.
3. `local.good`: a loss that parses as a number is trusted. `"NaN"` does not parse, but `"inf"` does
   (`tonumber("inf")` is infinity), so an infinite loss slips through. Only a finite loss is good.
4. `terraform_data.resume_gate`: a `gave_up` verdict lets the plan through. Only `fresh` or `resume` may
   continue.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/31-checkpoint-resume-gate/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 31-checkpoint-resume-gate fix PASS`; on `starter/` each task FAILs on its own bug.
