# Lab 36 starter: turns recorded repair requests into commands. It plans, and it is wrong in four ways (README tasks 1-4).

locals {
  decisions = [for r in var.requests : {
    ts     = r.ts
    unit   = r.unit
    action = r.action
    # TODO (task 1): a unit is trusted if it starts with a listed name.
    # TODO (task 2): every action is passed through.
    reason = anytrue([for u in var.policy.units : startswith(r.unit, u)]) ? null : "unit_not_listed"
  }]

  # TODO (task 3): the command is glued into one string for sh -c.
  accepted = [for d in local.decisions : {
    ts   = d.ts
    argv = ["sh", "-c", "${var.policy.program} ${d.action} ${d.unit}"]
  } if d.reason == null]

  refused = [for d in local.decisions : d if d.reason != null]

  # One report line per request, names JSON-escaped so a newline in a refused name cannot forge a second summary line.
  lines = concat(
    [for d in local.decisions : d.reason == null
      ? format("accept ts=%d argv=%s", d.ts, jsonencode(["sh", "-c", "${var.policy.program} ${d.action} ${d.unit}"]))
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
