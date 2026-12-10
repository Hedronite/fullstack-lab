# Lab 36: repair allowlist (a repair request becomes a command only if the policy lists it, and the command is an argument vector)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.
Nothing is executed: the command each request would become is data in a plan.

**Objectives:** TFA-2 (typed object and list input variables, `validation` blocks that refuse an unsafe policy,
`contains` for exact allowlist membership versus `startswith`, `for` expressions with `if` filters, conditional
expressions, `format` and `jsonencode` for escaped report lines, `concat`, outputs of complex types).

## Scenario

A self-healer reads recorded repair requests (`requests`: `ts`, `unit`, `action`) that came from a probe, a queue
or another service, so every field is data, never code. A policy (`policy`) names the `program` the healer runs,
the `actions` it may pass and the exact `units` it may act on. The default policy lists `api`, `worker` and the
systemd-escaped unit `mnt-data\x2dold.mount`; `healctl` is a stand-in program name.

The default requests mix honest repairs with traps: `api; touch /tmp/pwned` and `api-canary` only start like a
listed unit, `worker exec` asks for an action nobody listed, and one unit name carries a newline followed by a fake
`summary: accepted 9 refused 0` line.

The honest plan accepts a request only when its unit equals a listed name exactly and its action is listed, and
turns it into the vector `[program, action, unit]`: no shell sees it, so `;`, quotes and backslashes in an
argument are inert, and the escaped unit name reaches the program unchanged. Every refused request keeps its
name, JSON-escaped, in the report lines with a reason (`unit_not_listed` or `action_not_allowed`), and there is
exactly one summary line. The policy itself is checked too: a program that is a shell, or an empty allowlist,
is refused before any request is read. `starter/` plans, and is wrong in four ways.

## Tasks

1. `local.decisions` (`reason`): a unit is trusted when it starts with a listed name. Require an exact match.
2. `local.decisions` (`reason`): every action is passed through. Refuse an unlisted action with `action_not_allowed`.
3. `local.accepted` (`argv`): the command is glued into one string for `sh -c`. Make it `[program, action, unit]`.
4. `variables.tf` (`policy`): nothing checks the policy. Refuse an empty `units` or `actions` list and a shell
   (`sh`, `bash`, `/bin/sh`, ...) as the program.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/36-repair-allowlist/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer. Expected on `reference/`: `RESULT task1..task4 PASS` and
`RESULT 36-repair-allowlist fix PASS`; on `starter/` each task FAILs on its own bug.

Other path (not run here): in a real runner the same rule is an argument vector at the process API, for
example Rust `Command::new(program).arg(action).arg(unit)` or Bun `Bun.spawn([program, action, unit])`, and in
Kubernetes the same allowlist idea is RBAC `resourceNames` on the Deployments a healer may patch.
