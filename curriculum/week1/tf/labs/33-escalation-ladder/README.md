# Lab 33: escalation ladder (a supervisor that escalates to its parent when its own budget runs out, and a parent with a budget of its own)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-4 (a root module that calls a local child module `./modules/ladder`, passes inputs and reads
only its outputs; `terraform init` installs the local module) and TFA-2 (`lookup` with a default, `for`
expressions with `if` filters, `contains`, `reverse`, `min`, `pow`, conditional expressions, input
variable validation, a `postcondition` gate checked in a test plan).

## Scenario

A group of workers starts in order (`workers`, default `db`, `indexer`, `api`). Each worker has its own
restart budget (`policy.intensity`) inside its incident window, and the parent above the group has a budget of
group restarts (`policy.parent_intensity`) inside its own window. When worker `exited` stops:

- its window (`window[exited]`, missing means 0) holds fewer than `intensity` restarts: `restarting`, delay
  `min(10 x 2^window, 300)` seconds, `in_incident` = window + 1;
- otherwise the group escalates: every other worker still up (not in `down`) stops in reverse start order. If
  the parent's window (`parent_window`) holds fewer than `parent_intensity` group restarts the decision is
  `group_restarting`, every worker starts left to right, delay `min(30 x 2^parent_window, 600)` seconds,
  `in_incident` = parent_window + 1; else `abandoned` and nothing more restarts.

`modules/ladder` makes the decision; the root module wires inputs to it and `terraform_data.escalation_gate`
stops the plan when the parent abandons the group. `starter/` plans, and is wrong in four ways.

## Tasks

1. `variable "policy"` (root): any budget is accepted, so a budget of 0 (the first exit escalates or abandons at
   once) passes. Refuse `intensity` and `parent_intensity` outside 1 to 10, whole numbers only.
2. `local.abandon` (module): the parent abandons one group restart too late (`>` instead of `>=`). A parent
   window that already holds `parent_intensity` group restarts is abandoned.
3. `local.stopped` (module): workers stop in start order. The last started stops first.
4. `local.delay_s` (module): the group delay doubles without its 600 s cap.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/33-escalation-ladder/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 33-escalation-ladder fix PASS`; on `starter/` each task FAILs on its own bug.
