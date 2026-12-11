variable "policy" {
  description = "Canary and control versions, the allowed excess in percentage points, the smallest reading that counts, and the sources whose readings count."
  type = object({
    canary          = string
    control         = string
    max_excess_pct  = number
    min_requests    = number
    trusted_sources = list(string)
  })
  default = { canary = "v2", control = "v1", max_excess_pct = 2, min_requests = 20, trusted_sources = ["edge-lb"] }

  validation {
    condition     = var.policy.canary != var.policy.control
    error_message = "policy.canary and policy.control must be different versions."
  }

  validation {
    # No trusted source means every verdict is insufficient; a version listed as a source would vouch for itself.
    condition = (length(var.policy.trusted_sources) > 0 &&
      !contains(var.policy.trusted_sources, var.policy.canary) &&
    !contains(var.policy.trusted_sources, var.policy.control))
    error_message = "policy.trusted_sources must list at least one source, and neither the canary nor the control version."
  }
}

variable "readings" {
  description = "Readings as recorded, both versions mixed: ts (seconds), version, source (who reported it), requests, errors."
  type = list(object({
    ts       = number
    version  = string
    source   = string
    requests = number
    errors   = number
  }))
}
