# Lab 41: rolling heal floor (one scheduling pass of a rolling self-heal that keeps at least min_available replicas available)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.
No replica runs; each replica is a record of its `state` (available, ready_waiting, unready or starting) and how
long it has been ready (`ready_for_s`), and the queue lists the replicas waiting for replacement.

**Objectives:** TFA-1 (input variable validation on the layout, `terraform plan` and `terraform test` runs that
preview one pass, and a `postcondition` on a gate resource) and TFA-2 (`for` expressions with `if`, `slice`,
`min`, `max`, `length`, conditional expressions and index lookups over the queue). In spirit, the availability
floor is the operator policy of the day: a healer that repairs replicas must not take the service below it.

## Scenario

Healing a replicated service is itself a disruption: a healer that restarts every unhealthy replica at the same
moment can take the service down while fixing it. This lab decides one scheduling pass. With the default layout
(`replicas` 4, `min_available` 3, `min_ready_s` 10):

- a replica is `available` only when it is ready and has been ready for at least `min_ready_s`; a `ready_waiting`
  replica is ready but still inside that wait, so it does not count yet, while one ready for exactly 10 s counts;
- queued replicas are considered in request order; a replacement goes ahead only if at least `min_available`
  replicas stay available afterwards, and leaving exactly `min_available` is allowed;
- stopping a replica that is already out of rotation (`unready` or `starting`) costs no availability, so it can be
  replaced even when stopping an available replica would break the floor, and a deferred replica does not block it;
- when fewer replicas than the floor are available already, even out-of-rotation replicas wait.

The default snapshot queues web-0, web-1 and web-2 with all four available: web-0 is `replace` (4 to 3, at the
floor), web-1 and web-2 are `defer`. `terraform_data.floor_gate` stops the plan if a pass leaves fewer than
`min_available` replicas available. `starter/` plans, and is wrong in four ways.

## Tasks

1. `variable "layout"`: any layout is accepted, so a `min_available` of 5 on 4 replicas, a floor of 0 or a negative
   `min_ready_s` passes. Refuse `replicas` or `min_available` below 1 or not whole, `min_available` above
   `replicas`, and a negative `min_ready_s`.
2. `local.is_available`: a `ready_waiting` replica counts as available, so a replica that just turned ready is
   counted before `min_ready_s` has passed. Count a replica only when it is `available` and `ready_for_s` is at
   least `min_ready_s`.
3. `available_after` in `local.decisions`: every replacement is charged as a loss of one available replica, so an
   unready or starting replica is held back as if stopping it cost availability. Subtract 1 only when the replica
   is itself available.
4. `decision` in `local.plan`: a replacement that leaves exactly `min_available` replicas available is deferred
   (`>` instead of `>=`). Reaching the floor is allowed.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/41-rolling-heal-floor/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 41-rolling-heal-floor fix PASS`; on `starter/` each task FAILs on its own bug.
The in-lab gate `sh ci-gate.sh` (from the lab directory) checks reference PASS, starter FAIL, and that each
single-edit mutant fails on its own task only.
