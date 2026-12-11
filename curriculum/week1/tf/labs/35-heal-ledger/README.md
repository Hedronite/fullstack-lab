# Lab 35: heal ledger (honest heal times: keep open incidents, a median of self-heals, a human fix is not a self-heal)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-1 (resource lifecycle: `lifecycle { replace_triggered_by }` so a published record is
replaced when the record it was built from changes, and left alone when it does not) and TFA-2 (typed input
variables with `optional` attributes and defaults, a `validation` block, `for` expressions with `if`
filters, `sort`, `format`, `tonumber`, `slice`, `floor`, `sum`, `jsonencode`, conditional expressions).

## Scenario

A reconciler's own record has been paired into incidents (`incidents`): each has the capture it came from,
its unit, `start` (the opening repair), `converged` (the next converged; missing while still open),
`needs_human` (a needs_human came first) and `record_end` (the last timestamp in that record). The default is
six incidents from five captures: `heal` 10 s, `liar` 30 s, `relapse` 40 s and then open again at 100,
`stuck` handed to a person and still open, `humanfixed` closed at 300 s after a person fixed it.

The honest report keeps every incident: `closed + open = incidents`. An incident still open when its record
ends is right-censored, so its age (`record_end - start`) is a lower bound, printed as "at least". The
headline is the median heal time of the incidents the reconciler closed itself, next to the counts; the mean
is not the headline (here the mean of all closed incidents is 95 s, the median of self-heals 30 s), and with no
self-closed incident there is no median. An incident closed after a needs_human was healed by a person.

`terraform_data.incidents` records the incident set; `terraform_data.report` is the published report. A new
incident set is a new report, so the report is replaced rather than edited in place. `starter/` plans, and is
wrong in four ways.

## Tasks

1. `local.closed` / `local.open`: unfinished incidents are dropped. Keep them as open, with their at-least age.
2. `local.median`: the headline is the mean. Make it the median of self-heals, and null when nothing self-closed.
3. `local.self`: every closed incident is credited to the reconciler. A closed incident after needs_human is a
   human fix.
4. `terraform_data.report`: a new incident set updates the report in place. Replace it when
   `terraform_data.incidents` changes, and leave it alone when the set is the same.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/35-heal-ledger/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 35-heal-ledger fix PASS`; on `starter/` each task FAILs on its own bug.

Other path (not run here): with many open incidents, a Kaplan-Meier estimate gives a heal-time distribution
that uses the censored ages instead of discarding them (NIST/SEMATECH e-Handbook 8.2.1.5).
