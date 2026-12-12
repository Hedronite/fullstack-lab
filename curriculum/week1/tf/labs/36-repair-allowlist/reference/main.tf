# Lab 36 reference: a repair request becomes a command only if the policy lists its unit exactly and its action,
# and the command is an argument vector [program, action, unit] handed to the program, never a string for a shell.

locals {
  decisions = [for r in var.requests : {
    ts     = r.ts
    unit   = r.unit
    action = r.action
    # Task 1: the unit must equal a listed name exactly; a name that merely starts like one is refused.
    # Task 2: only listed actions run; anything else is refused, never passed through.
    reason = !contains(var.policy.units, r.unit) ? "unit_not_listed" : (
      !contains(var.policy.actions, r.action) ? "action_not_allowed" : null
    )
  }]

  # Task 3: an argument vector; no shell sees it, so ; quotes and backslashes in an argument are inert.
  accepted = [for d in local.decisions : {
    ts   = d.ts
    argv = [var.policy.program, d.action, d.unit]
  } if d.reason == null]

  refused = [for d in local.decisions : d if d.reason != null]

  # One report line per request, names JSON-escaped so a newline in a refused name cannot forge a second summary line.
  lines = concat(
    [for d in local.decisions : d.reason == null
      ? format("accept ts=%d argv=%s", d.ts, jsonencode([var.policy.program, d.action, d.unit]))
      : format("refuse ts=%d unit=%s action=%s reason=%s", d.ts, jsonencode(d.unit), jsonencode(d.action), d.reason)
    ],
    [format("summary: accepted %d refused %d", length(local.accepted), length(local.refused))],
  )
}

resource "terraform_data" "repair_plan" {
  input = local.lines
}

output "accepted" {
  value = local.accepted
}

output "refused" {
  value = local.refused
}

output "lines" {
  value = local.lines
}

output "summary" {
  value = { accepted = length(local.accepted), refused = length(local.refused) }
}
