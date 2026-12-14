# Lab 40: watchdog silence (a watchdog that notices a worker that is still running but has gone silent, with a separate, longer grace for a worker that is still starting)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.
No worker runs; each worker is a record of its `phase` and how long it has been silent (`silent_s`).

**Objectives:** TFA-4 (a root module that calls a local child module `./modules/watchdog` once per worker with
`for_each` keyed by worker name, passes inputs and reads only its outputs `module.watchdog[name].decision`;
`terraform init` installs the local module) and TFA-2 (`for` expressions over module instances, `sort`, `join`,
multiplication for the liveness timeout, conditional expressions, input variable validation, and a `postcondition`
gate checked in a test plan). DOP-2.1 in spirit: the child module is the reusable component.

## Scenario

A supervisor that only reacts to exits never restarts a worker that is still running but makes no progress.
The watchdog watches each worker instead. With the default layout (`period_s` 10, `failure_threshold` 3,
`startup_grace_s` 60):

- a `live` worker is `hung` once `period_s x failure_threshold` = 30 s pass without a heartbeat;
- a `starting` worker, which has not sent its first heartbeat yet, gets the longer `startup_grace_s` = 60 s,
  and is `startup_timeout` once that passes, so a slow starter is not killed for being slow;
- silence equal to the deadline counts: at exactly 30 s (live) or 60 s (starting) the worker is past it;
- otherwise the worker is `ok`.

`modules/watchdog` makes the decision for one worker; the root module calls it with `for_each = var.workers`,
collects the silent workers, and `terraform_data.silence_gate` stops the plan when any worker is past its
deadline. `starter/` plans, and is wrong in four ways.

## Tasks

1. `variable "layout"` (root): any timing is accepted, so a `startup_grace_s` equal to the 30 s liveness timeout
   (no extra grace for a slow starter) or a `period_s` of 0 passes. Refuse `period_s` or `failure_threshold`
   below 1 or not whole, and refuse `startup_grace_s` that is not greater than `period_s x failure_threshold`.
2. `local.liveness_timeout_s` (module): the liveness timeout adds `period_s` and `failure_threshold` (13 s).
   It is `period_s x failure_threshold` (30 s by default).
3. `local.deadline_s` (module): a starting worker gets the liveness timeout, so a slow starter silent for 40 s is
   declared `startup_timeout`. A starting worker is judged by `startup_grace_s`.
4. `local.overdue` (module): a worker silent for exactly its deadline is still `ok` (`>` instead of `>=`).
   Silence that reaches the deadline is past it.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/40-watchdog-silence/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 40-watchdog-silence fix PASS`; on `starter/` each task FAILs on its own bug.
The in-lab gate `sh ci-gate.sh` (from the lab directory) checks reference PASS, starter FAIL, and that each
single-edit mutant fails on its own task only.
