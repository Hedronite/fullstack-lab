locals {
  p = var.policy

  # The check a checkpoint should carry: the first 16 hex digits of sha256 over its own fields.
  # A checkpoint whose stored check differs was cut short or edited, so it is not trusted.
  verified = [for c in var.checkpoints : c
  if c.check == substr(sha256("step=${c.step};sum=${c.sum};loss=${c.loss}"), 0, 16)]

  # A loss must be a finite number. "NaN" does not parse, but "inf" does, so parsing alone is
  # not enough: an infinite loss is larger than the largest finite double.
  good = [for c in local.verified : c
  if can(tonumber(c.loss)) && try(abs(tonumber(c.loss)) <= 1.7976931348623157e308, false)]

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

# The resume gate. Planning fails unless the run may start fresh or resume from a good checkpoint.
resource "terraform_data" "resume_gate" {
  input = { resume_from = local.resume_from, verdict = local.verdict }

  lifecycle {
    postcondition {
      condition     = contains(["fresh", "resume"], self.input.verdict)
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
