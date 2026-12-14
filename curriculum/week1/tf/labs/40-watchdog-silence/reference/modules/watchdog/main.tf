locals {
  # A live worker is hung once period_s x failure_threshold seconds pass without a heartbeat.
  liveness_timeout_s = var.period_s * var.failure_threshold

  # A worker that has not sent its first heartbeat is judged by the longer startup grace.
  deadline_s = var.phase == "starting" ? var.startup_grace_s : local.liveness_timeout_s

  # Silence that reaches the deadline counts: at exactly the deadline the worker is past it.
  overdue = var.silent_s >= local.deadline_s

  decision = !local.overdue ? "ok" : var.phase == "starting" ? "startup_timeout" : "hung"
}

output "deadline_s" {
  value = local.deadline_s
}

output "decision" {
  value = local.decision
}

output "kill" {
  description = "True when the worker is past its deadline: it is still running, so it must be killed before it is restarted."
  value       = local.overdue
}
