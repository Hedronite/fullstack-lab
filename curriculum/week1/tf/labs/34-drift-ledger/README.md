# Lab 34: drift ledger (notice drift, replace on a new version, leave an outside note alone, hand a unit to a person)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-1 (resource lifecycle: `triggers_replace` to force replacement on a new version while other
changes update in place; `lifecycle { ignore_changes }` so Terraform shares an object's attribute with another
process; reconciling drift between a desired state and what was observed) and TFA-2 (`for` expressions with
`if` filters, `lookup` with a default, `contains`, `min`, `pow`, conditional expressions, a `postcondition`
gate checked in a test plan).

## Scenario

A small reconciler keeps two units running (`desired`, default `api` v2 x2 and `worker` v1 x1, backoff
`base_s` 10, `cap_s` 40, `give_up_after` 5). The last probe's view is `observed`; failed repairs since each
unit was last in sync are in `failures` (missing means 0). For each unit:

- it matches its observation: `in_sync`;
- it differs, or was not observed at all, and its failures reached `give_up_after`: `needs_human`, and
  `terraform_data.needs_human_gate` stops the plan;
- it differs with some failures: `backing_off`, waiting `min(base_s x 2^(failures-1), cap_s)` seconds;
- it differs with no failures yet: `repairing`.

Each unit has a record, `terraform_data.unit`. A new version is a new deployment and replaces the record; a
replica change updates it in place. An on-call process writes a note per unit (`annotations`); Terraform
creates `terraform_data.annotation` once and must not overwrite it afterwards. `starter/` plans, and is wrong
in four ways.

## Tasks

1. `terraform_data.unit`: a version change updates the record in place. Make a new version replace it, and
   leave a replica change as an in-place update.
2. `terraform_data.annotation`: a later value overwrites the note. Once created, Terraform must ignore the
   note when planning updates.
3. `local.drifted`: a unit missing from `observed` counts as in sync. Not being seen is drift.
4. `local.state`: a unit is handed to a person one failure too late (`>` instead of `>=`).

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/34-drift-ledger/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 34-drift-ledger fix PASS`; on `starter/` each task FAILs on its own bug.
