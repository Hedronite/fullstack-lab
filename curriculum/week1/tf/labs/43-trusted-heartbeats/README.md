# Lab 43: trusted heartbeats (which recorded heartbeats the watchdog believed)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost,
and no cluster. No worker runs and no tag is computed here: each recorded heartbeat carries `tag_ok` (whether its
tag verified under its worker's key), `current` (whether it names the instance the layout lists as current),
`running` (whether that worker was up), its `seq` and the `last_seq` accepted before it arrived. The layout keys
are lab fixture keys, not real secrets.

**Objectives:** TFA-2 (`sensitive = true` on the `layout` variable that holds the worker keys, input variable
validation, `nonsensitive` to export only a key length) and, in spirit, CKS cluster hardening (credentials that
are bound to what is current) and runtime monitoring (every rejected heartbeat is recorded with a reason). The lab
answers the day's security question: which heartbeats may the watchdog believe before it decides a worker is alive.

## Scenario

A heartbeat is a message, and a message can come from the wrong sender, be replayed, or be forged. The watchdog
believes a heartbeat only if its tag verifies, it names the current instance, the worker is up, and its `seq` is
higher than the last accepted `seq`. The checks run in that order, so the reason given is the first one that
fails, and the tag is checked first: a heartbeat whose tag does not verify is `bad_tag` whatever else is wrong
with it. A rejected heartbeat never keeps a silent worker from being restarted.

With the default record:

```
accept ts=10 worker=api instance=api-2 seq=1
accept ts=15 worker=worker instance=worker-1 seq=1
reject ts=20 worker=api instance=api-1 seq=2 reason=wrong_instance
reject ts=25 worker=api instance=api-2 seq=2 reason=bad_tag
reject ts=30 worker=api instance=api-1 seq=3 reason=bad_tag
reject ts=35 worker=api instance=api-2 seq=1 reason=replayed
reject ts=40 worker=worker instance=worker-1 seq=1 reason=not_running
accept ts=45 worker=api instance=api-2 seq=2
```

and the summary `heartbeats` 8, `accepted` 3, `rejected` 5, `by_reason` bad_tag 2, wrong_instance 1, not_running 1,
replayed 1. `accepted + rejected` equals `heartbeats`, and a `postcondition` on `terraform_data.verdicts` stops
the apply if it does not.

The heartbeat at 30 is the instructive one: its tag does not verify and it names `api-1`, which is not current.
It is `bad_tag`, because the other reasons are only given for authentic heartbeats. The heartbeat at 35 repeats
`seq` 1, the last accepted seq, so it is `replayed`.

The worker keys in `layout` never leave the configuration in clear: `key_lengths` reports only each key's length
(`api` 16, `worker` 19). `starter/` plans and applies, and is wrong in four ways.

## Tasks

1. `variable "layout"` and `variable "heartbeats"`: the layout that holds the worker keys is not marked
   sensitive, a layout that lists the same worker twice is accepted, and a heartbeat with a negative `ts`, a
   `seq` below 1, a negative `last_seq` or a fractional `seq` is accepted. Mark `layout` sensitive, refuse a
   duplicate worker, and refuse those malformed heartbeats.
2. `verdict` in `local.verdicts`: the current instance is checked before the tag, so the heartbeat at 30 is
   reported as `wrong_instance`. Check the tag first, so it is `bad_tag`.
3. The replay check uses `seq < last_seq`, so the heartbeat at 35, which repeats `seq` 1, is accepted. A `seq`
   equal to the last accepted `seq` is a replay too.
4. `output "keys"` publishes every worker key in clear. Export `key_lengths` instead.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/43-trusted-heartbeats/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 43-trusted-heartbeats fix PASS`; on `starter/` each task FAILs on its own bug.
The in-lab gate `sh ci-gate.sh` (from the lab directory) checks reference PASS, starter FAIL, and that each
single-edit mutant fails on its own task only.
