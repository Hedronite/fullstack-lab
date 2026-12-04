variable "policy" {
  description = "Which version is the canary, which is the control, the allowed excess in percentage points, and the smallest reading that counts."
  type = object({
    canary         = string
    control        = string
    max_excess_pct = number
    min_requests   = number
  })
  default = { canary = "v2", control = "v1", max_excess_pct = 2, min_requests = 20 }

  # TODO 1: a policy whose canary and control name the same version is accepted. Refuse it.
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
