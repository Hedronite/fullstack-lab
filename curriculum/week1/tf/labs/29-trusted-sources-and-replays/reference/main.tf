locals {
  p = var.policy

  # Only readings from a source listed exactly in trusted_sources count. A name that merely starts like a
  # trusted one is a different source.
  trusted   = [for r in var.readings : r if contains(local.p.trusted_sources, r.source)]
  untrusted = [for r in var.readings : r if !contains(local.p.trusted_sources, r.source)]

  # A reading with the same ts, version and source as another is a replay: keep one copy.
  by_key   = { for r in local.trusted : "${r.ts}/${r.version}/${r.source}" => r... }
  unique   = [for k, rs in local.by_key : rs[0]]
  replayed = length(local.trusted) - length(local.unique)

  canary  = [for r in local.unique : r if r.version == local.p.canary]
  lo      = length(local.canary) > 0 ? min(local.canary[*].ts...) : 0
  hi      = length(local.canary) > 0 ? max(local.canary[*].ts...) : -1
  control = [for r in local.unique : r if r.version == local.p.control && r.ts >= local.lo && r.ts <= local.hi]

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

  verdict = (local.cr < local.p.min_requests || local.kr < local.p.min_requests ? "insufficient" :
  100 * local.ce * local.kr > (100 * local.ke + local.p.max_excess_pct * local.kr) * local.cr ? "bad" : "good")
}

# The promotion gate. Planning fails unless the trusted evidence says good: bad and insufficient both stop it.
resource "terraform_data" "promotion_gate" {
  input = { canary = local.p.canary, verdict = local.verdict }

  lifecycle {
    postcondition {
      condition     = self.input.verdict == "good"
      error_message = "Promotion needs a good verdict from trusted readings; this canary is bad or the evidence is insufficient."
    }
  }
}

output "pooled" {
  value = local.pooled
}

output "trust" {
  description = "Readings left out before pooling: how many were untrusted and from which sources, and how many replays."
  value = {
    untrusted         = length(local.untrusted)
    untrusted_sources = sort(distinct(local.untrusted[*].source))
    replayed          = local.replayed
  }
}

output "verdict" {
  value = local.verdict
}
