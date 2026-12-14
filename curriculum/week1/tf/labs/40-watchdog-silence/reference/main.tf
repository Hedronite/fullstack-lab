# The root module calls the local watchdog module once per worker, keyed by worker name,
# and reports the module's decisions.
module "watchdog" {
  source   = "./modules/watchdog"
  for_each = var.workers

  worker            = each.key
  phase             = each.value.phase
  silent_s          = each.value.silent_s
  period_s          = var.layout.period_s
  failure_threshold = var.layout.failure_threshold
  startup_grace_s   = var.layout.startup_grace_s
}

# The silence gate. Planning fails when any worker has gone silent past its deadline:
# a worker that is still running but makes no progress must not pass unnoticed.
resource "terraform_data" "silence_gate" {
  input = { silent = local.silent_workers }

  lifecycle {
    postcondition {
      condition     = length(self.input.silent) == 0
      error_message = "Silent workers: ${join(", ", local.silent_workers)}. A worker past its deadline is hung or never started; it must be killed and restarted."
    }
  }
}

locals {
  silent_workers = sort([for name, m in module.watchdog : name if m.decision != "ok"])
}

output "decisions" {
  description = "Decision per worker: ok, hung or startup_timeout."
  value       = { for name, m in module.watchdog : name => m.decision }
}

output "deadlines" {
  description = "Deadline in seconds per worker: the startup grace while starting, period_s x failure_threshold once live."
  value       = { for name, m in module.watchdog : name => m.deadline_s }
}

output "silent" {
  description = "Workers past their deadline, sorted by name."
  value       = local.silent_workers
}
