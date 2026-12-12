# The root module only wires inputs to the ladder module and gates the plan on its decision.
module "ladder" {
  source = "./modules/ladder"

  intensity        = var.policy.intensity
  parent_intensity = var.policy.parent_intensity
  workers          = var.workers
  window           = var.window
  parent_window    = var.parent_window
  down             = var.down
  exited           = var.exited
}

# The escalation gate. Planning fails when the parent has spent its own budget: a person must look.
resource "terraform_data" "escalation_gate" {
  input = { decision = module.ladder.decision, cause = var.exited }

  lifecycle {
    postcondition {
      condition     = self.input.decision != "abandoned"
      error_message = "The parent abandoned the group: its own budget of group restarts is spent, so nothing more restarts on its own."
    }
  }
}

output "decision" {
  value = module.ladder.decision
}

output "delay_s" {
  value = module.ladder.delay_s
}

output "stopped" {
  value = module.ladder.stopped
}

output "then_start" {
  value = module.ladder.then_start
}

output "in_incident" {
  value = module.ladder.in_incident
}
