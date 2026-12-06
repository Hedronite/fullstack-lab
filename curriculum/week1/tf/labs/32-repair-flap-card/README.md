# Lab 32: repair flap card (a bounded flap policy, a recent window, a flap threshold, the reason on the card)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-2 (`for` expressions with `if` filters, `contains`, `trimspace`, `max`, `reverse`, `try`,
`strcontains` in tests, input variable validation) and TFA-1 (a `postcondition` gate checked in a test plan).

## Scenario

A restarter writes one line per automatic action: `t` (whole seconds on one clock), `action` (`restart` or
`rollback`) and the `reason` it acted. This root module turns that log and a flap policy (`window` seconds,
`flap_at` actions) into one status card read at `now`, which is passed in, never read from a hidden clock.
A line with an unknown action or an empty reason is unreadable, and an action dated after `now` cannot be
trusted: either makes the state `unknown`. No actions is `quiet`; `flap_at` or more actions no older than
`window` seconds is `flapping` (escalate to a person); at least one recent action is `acting`; only older
actions is `settled`. Every card after the first action names the last action, its age and its reason.
`terraform_data.panel_gate` stops the plan when the card needs a person (`flapping` or `unknown`).
`starter/` plans, and is wrong in four ways.

## Tasks

1. `variable "policy"`: any `window` and any `flap_at` are accepted, so a zero-second window or a threshold of
   1 (every single repair is "flapping") passes. Refuse `window` below 1 and `flap_at` outside 2 to 10, whole
   numbers only.
2. `local.in_window`: the window is ignored, so repairs from long ago count as recent and an old, settled
   service looks like it is flapping. Count only actions no older than `window` seconds; an action exactly
   `window` seconds old still counts, one second older does not.
3. `local.state`: flapping starts one action too late (`>` instead of `>=`). `flap_at` actions in the window
   is flapping.
4. `local.last_line`: the reason is dropped, so the card says a restart happened but not why. Name the last
   action, its age and its reason.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/32-repair-flap-card/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 32-repair-flap-card fix PASS`; on `starter/` each task FAILs on its own bug.
