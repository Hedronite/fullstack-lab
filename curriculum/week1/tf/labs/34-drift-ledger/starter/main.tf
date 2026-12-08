locals {
  by_name = { for u in var.desired.units : u.name => u }

  # Drift: a unit whose observation differs from the desired state, or that was not observed at all.
  drifted = [
    for u in var.desired.units : u.name
    # TODO 3: a unit that was not observed at all is drift too.
    if lookup(var.observed, u.name, null) == null ? false : (
      var.observed[u.name].version != u.version || var.observed[u.name].replicas != u.replicas
    )
  ]

  failures = { for u in var.desired.units : u.name => lookup(var.failures, u.name, 0) }

  state = {
    for u in var.desired.units : u.name => (
      !contains(local.drifted, u.name) ? "in_sync" :
      # TODO 4: give_up_after failed repairs hands the unit to a person.
      local.failures[u.name] > var.desired.give_up_after ? "needs_human" :
      local.failures[u.name] > 0 ? "backing_off" : "repairing"
    )
  }

  # Wait before the next repair: base_s x 2^(failures-1), never above cap_s.
  delay_s = {
    for name, s in local.state : name => (
      s == "backing_off" ? min(var.desired.base_s * pow(2, local.failures[name] - 1), var.desired.cap_s) : 0
    )
  }
}

# One record per unit. A new version is a new deployment: replace the record. A replica change updates it in place.
resource "terraform_data" "unit" {
  for_each = local.by_name

  input = { version = each.value.version, replicas = each.value.replicas }
  # TODO 1: a new version must replace this record; a replica change alone must not.
}

# The on-call note is written by another process after creation; Terraform must not undo it.
resource "terraform_data" "annotation" {
  for_each = var.annotations

  input = each.value
  # TODO 2: once created, Terraform must not overwrite the note when planning updates.
}

# The gate: planning stops when any unit is handed to a person.
resource "terraform_data" "needs_human_gate" {
  input = [for name, s in local.state : name if s == "needs_human"]

  lifecycle {
    postcondition {
      condition     = length(self.input) == 0
      error_message = "A unit needs a person: its failed repairs reached give_up_after, so nothing repairs it on its own."
    }
  }
}

output "drifted" {
  value = local.drifted
}

output "state" {
  value = local.state
}

output "delay_s" {
  value = local.delay_s
}

output "unit_ids" {
  value = { for k, r in terraform_data.unit : k => r.id }
}

output "annotation" {
  value = { for k, r in terraform_data.annotation : k => r.output }
}
