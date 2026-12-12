variable "policy" {
  description = "Which version is the canary, which is the control, the allowed excess in percentage points, and the smallest reading that counts."
  type = object({
    canary         = string
    control        = string
    max_excess_pct = number
    min_requests   = number
  })
  default = { canary = "v2", control = "v1", max_excess_pct = 2, min_requests = 20 }

  validation {
    # A version compared with itself always looks fine.
    condition     = var.policy.canary != var.policy.control
    error_message = "policy.canary and policy.control must be different versions."
  }
}

variable "readings" {
  description = "Readings from the monitoring system, both versions mixed: ts (seconds), version, requests, errors."
  type = list(object({
    ts       = number
    version  = string
    requests = number
    errors   = number
  }))
}
