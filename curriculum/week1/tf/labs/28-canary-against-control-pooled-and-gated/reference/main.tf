locals {
  p      = var.policy
  canary = [for r in var.readings : r if r.version == local.p.canary]
  lo     = length(local.canary) > 0 ? min(local.canary[*].ts...) : 0
  hi     = length(local.canary) > 0 ? max(local.canary[*].ts...) : -1
  # Control readings count only inside the canary's own window, so both are compared over the same time.
  control = [for r in var.readings : r if r.version == local.p.control && r.ts >= local.lo && r.ts <= local.hi]

  # Thin readings (under min_requests) are left out; each version is pooled as a ratio of sums.
  c_used = [for r in local.canary : r if r.requests >= local.p.min_requests]
  k_used = [for r in local.control : r if r.requests >= local.p.min_requests]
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

# The promotion gate. Planning fails while the canary is worse than its control.
resource "terraform_data" "promotion_gate" {
  input = { canary = local.p.canary, verdict = local.verdict }

  lifecycle {
    postcondition {
      condition     = self.input.verdict != "bad"
      error_message = "The canary's pooled error rate exceeds the control's by more than the limit; do not promote."
    }
  }
}

output "pooled" {
  description = "Errors and requests pooled per version, thin readings and out-of-window control readings left out."
  value       = local.pooled
}

output "verdict" {
  value = local.verdict
}
