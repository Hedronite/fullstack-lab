locals {
  own = lookup(var.window, var.exited, 0)

  # The worker still has budget while its window holds fewer than intensity restarts.
  escalate = local.own >= var.intensity

  # The parent abandons once its own window already holds parent_intensity group restarts.
  abandon = local.escalate && var.parent_window >= var.parent_intensity

  decision = !local.escalate ? "restarting" : local.abandon ? "abandoned" : "group_restarting"

  # Every other worker that is still up stops, in reverse start order (the last started stops first).
  others_up = [for w in var.workers : w if w != var.exited && !contains(var.down, w)]
  stopped   = local.escalate ? reverse(local.others_up) : []

  # A group restart starts every worker, left to right, each with a fresh budget.
  then_start = local.decision == "group_restarting" ? var.workers : []

  # Delays double on the window that is being charged: 10 s capped at 300 s for a worker, 30 s capped at 600 s for the group.
  delay_s = (local.decision == "restarting" ? min(10 * pow(2, local.own), 300) :
    local.decision == "group_restarting" ? min(30 * pow(2, var.parent_window), 600) :
  0)

  in_incident = local.decision == "restarting" ? local.own + 1 : local.decision == "group_restarting" ? var.parent_window + 1 : var.parent_window
}

output "decision" {
  value = local.decision
}

output "delay_s" {
  value = local.delay_s
}

output "stopped" {
  value = local.stopped
}

output "then_start" {
  value = local.then_start
}

output "in_incident" {
  description = "Restarts in the charged window including this one; for abandoned, the parent's window size."
  value       = local.in_incident
}
