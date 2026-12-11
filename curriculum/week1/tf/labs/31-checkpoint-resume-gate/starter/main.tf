locals {
  p = var.policy

  # TODO 2: every checkpoint is trusted as written. Keep only those whose check matches the first 16
  # hex digits of sha256("step=<step>;sum=<sum>;loss=<loss>").
  verified = var.checkpoints

  # TODO 3: a loss that parses as a number is trusted. Only a finite loss is good.
  good = [for c in local.verified : c if can(tonumber(c.loss))]

  good_steps = [for c in local.good : c.step]

  # Every checkpoint that is not used is named with its reason (set aside, never deleted).
  set_aside = concat(
    [for c in var.checkpoints : { step = c.step, reason = "checksum" } if !contains(local.verified, c)],
    [for c in local.verified : { step = c.step, reason = "loss_not_finite" } if !contains(local.good, c)],
  )

  resume_from = length(local.good_steps) > 0 ? max(local.good_steps...) : -1

  verdict = (var.rollbacks > local.p.max_rollbacks ? "gave_up" :
    length(var.checkpoints) == 0 ? "fresh" :
  length(local.good_steps) == 0 ? "no_good_checkpoint" : "resume")
}

# The resume gate.
resource "terraform_data" "resume_gate" {
  input = { resume_from = local.resume_from, verdict = local.verdict }

  lifecycle {
    postcondition {
      # TODO 4: a gave_up verdict lets the plan through. Only fresh or resume may continue.
      condition     = self.input.verdict != "no_good_checkpoint"
      error_message = "The run may not continue: no good checkpoint is left, or the rollback budget is spent (gave_up)."
    }
  }
}

output "resume_from" {
  description = "Step of the newest good checkpoint, or -1 when there is none."
  value       = local.resume_from
}

output "set_aside" {
  value = local.set_aside
}

output "verdict" {
  value = local.verdict
}
