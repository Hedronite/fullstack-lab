locals {
  p      = var.policy
  canary = [for r in var.readings : r if r.version == local.p.canary]
  lo     = length(local.canary) > 0 ? min(local.canary[*].ts...) : 0
  hi     = length(local.canary) > 0 ? max(local.canary[*].ts...) : -1
  # TODO 2: every control reading is pooled, including the quiet ones from before the canary started.
  control = [for r in var.readings : r if r.version == local.p.control]

  # TODO 3: a reading under min_requests is pooled like any other. Leave thin readings out.
  c_used = local.canary
  k_used = local.control
  pooled = {
    canary  = { requests = sum(concat([0], local.c_used[*].requests)), errors = sum(concat([0], local.c_used[*].errors)) }
    control = { requests = sum(concat([0], local.k_used[*].requests)), errors = sum(concat([0], local.k_used[*].errors)) }
  }
  ce = local.pooled.canary.errors
  cr = local.pooled.canary.requests
  ke = local.pooled.control.errors
  kr = local.pooled.control.requests

  # ce/cr - ke/kr > m/100  <=>  100*ce*kr > (100*ke + m*kr)*cr, whole numbers only.
  verdict = (local.cr < local.p.min_requests || local.kr < local.p.min_requests ? "insufficient" :
    100 * local.ce * local.kr > (100 * local.ke + local.p.max_excess_pct * local.kr) * local.cr ? "bad" : "good")
}

# The promotion gate.
resource "terraform_data" "promotion_gate" {
  input = { canary = local.p.canary, verdict = local.verdict }

  # TODO 4: nothing stops a plan while the verdict is "bad". Add a postcondition.
}

output "pooled" {
  description = "Errors and requests pooled per version, thin readings and out-of-window control readings left out."
  value       = local.pooled
}

output "verdict" {
  value = local.verdict
}
