# Lab 42: deferred wait ledger (how long each deferred replica waited, and how its wait ended)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.
No replica runs; each wait is a record of when a replica was deferred (`opened`), when it was replaced
(`replaced_at`, if it was), when it became ready again while still deferred (`recovered_at`, if it did), and when
its record ends (`record_end`).

**Objectives:** TFA-1 (input variable validation on the recorded waits, adopting an existing record with an
`import` block, and a `postcondition` on the ledger record) and TFA-2 (`for` expressions with `if`, maps keyed by
a sortable string, `sort`, conditional expressions and string templates). In spirit, the ledger answers the day's
Data question: how long did a deferred replica wait, and did its wait end as replaced, recovered, or still waiting.

## Scenario

A healer that must keep an availability floor defers replacing some replicas. A wait opens at the deferral. It
ends as `replaced` at the replica's later replacement, or as `recovered` when the replica became ready again while
still deferred (a deferred replica that recovers on its own is never replaced), or it is still open when the
record ends. A wait still open is reported as `still_waiting` with an "at least" age, never dropped and never
counted as replaced.

With the default waits:

```
replica-b defer 10 recovered 25 wait 15
replica-c defer 10 replaced 60 wait 50
replica-d defer 40 still_waiting at_least 50
replica-a defer 70 still_waiting at_least 20
```

and the report `deferrals` 4, `replaced` 1, `recovered` 1, `still_waiting` 2, `replaced_wait_s` [50],
`recovered_wait_s` [15], `still_waiting_at_least_s` [50, 20]. `replaced + recovered + still_waiting` equals
`deferrals`, and a `postcondition` on `terraform_data.ledger` stops the apply if it does not.

The ledger record was written earlier by another tool. Its id is in `ledger_id`, and an `import` block adopts
that record so the apply imports it (`1 imported, 0 added`) instead of creating a new one.
`starter/` plans and applies, and is wrong in four ways.

## Tasks

1. `variable "waits"`: any record is accepted, so a replacement before the wait opened, a recovery after
   `record_end`, or a `record_end` before `opened` passes. Refuse a negative `opened`, a `record_end` before
   `opened`, and a `replaced_at` or `recovered_at` before `opened` or after `record_end`.
2. `ended` and `ended_at` in `local.waits`: a replacement is checked first, so a replica that recovered at 25 and
   whose replacement was recorded at 60 is reported as replaced after 50 s. A recovery no later than the
   replacement ends the wait as recovered, at the recovery ts (15 s).
3. `still_waiting_at_least_s`: the list is empty, so waits still open when the record ends lose their "at least"
   ages. List `record_end - opened` for each still-waiting wait.
4. The `import` block is missing, so the apply creates a new ledger record with a new id. Adopt the existing
   record by `var.ledger_id`.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/42-deferred-wait-ledger/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 42-deferred-wait-ledger fix PASS`; on `starter/` each task FAILs on its own bug.
The in-lab gate `sh ci-gate.sh` (from the lab directory) checks reference PASS, starter FAIL, and that each
single-edit mutant fails on its own task only.
