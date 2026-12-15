# One scheduling pass of a rolling self-heal. Queued replicas are considered in request order.
# A replacement may go ahead only if at least min_available replicas stay available afterwards.
# Stopping a replica that is already out of rotation costs no availability; stopping an
# available replica costs one.
locals {
  # A replica counts as available only when it is ready and has been ready for at least min_ready_s.
  # A ready_waiting replica is ready but still inside that wait, so it does not count yet.
  is_available = {
    for name, r in var.snapshot.replicas :
    name => r.state == "available" && r.ready_for_s >= var.layout.min_ready_s
  }
  available = length([for name, ok in local.is_available : name if ok])

  # How many available replicas may be stopped before the floor is reached.
  spare = max(local.available - var.layout.min_available, 0)

  queued_available = [for name in var.snapshot.queue : local.is_available[name]]

  decisions = [for i, name in var.snapshot.queue : {
    replica = name
    was     = local.is_available[name] ? "available" : "unready"
    # Available replicas earlier in the queue are stopped first, until the spare ones run out.
    available_after = local.is_available[name] ? (
      local.available - min(length([for a in slice(local.queued_available, 0, i) : a if a]), local.spare) - 1
      ) : (
      local.available - min(length([for a in slice(local.queued_available, 0, i) : a if a]), local.spare)
    )
  }]

  plan = [for d in local.decisions : merge(d, {
    # Reaching the floor is allowed: available_after == min_available still keeps min_available replicas.
    decision = d.available_after >= var.layout.min_available ? "replace" : "defer"
  })]

  replaced = [for d in local.plan : d.replica if d.decision == "replace"]
  deferred = [for d in local.plan : d.replica if d.decision == "defer"]
  available_after_pass = local.available - length([for d in local.plan : d.replica if d.decision == "replace" && d.was == "available"])
}

# The availability gate. Planning fails when this pass would leave fewer than min_available
# replicas available, so a healer cannot take the service below its floor while repairing it.
resource "terraform_data" "floor_gate" {
  input = {
    available_after_pass = local.available_after_pass
    available_before     = local.available
    min_available        = var.layout.min_available
  }

  lifecycle {
    postcondition {
      condition     = self.input.available_after_pass >= min(self.input.min_available, self.input.available_before)
      error_message = "This pass leaves ${self.input.available_after_pass} replicas available, below the floor of ${self.input.min_available}."
    }
  }
}

output "available" {
  description = "Replicas available at the start of the pass."
  value       = local.available
}

output "plan" {
  description = "Decision per queued replica, in request order: replace or defer, with was and available_after."
  value       = local.plan
}

output "decisions" {
  description = "Decision per queued replica, keyed by replica name."
  value       = { for d in local.plan : d.replica => d.decision }
}

output "replaced" {
  description = "Queued replicas replaced in this pass, in request order."
  value       = local.replaced
}

output "deferred" {
  description = "Queued replicas deferred because replacing them would break the availability floor, in request order."
  value       = local.deferred
}

output "available_after_pass" {
  description = "Replicas still available after the replacements chosen in this pass."
  value       = local.available_after_pass
}
