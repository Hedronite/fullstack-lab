variable "desired" {
  description = "The desired state: backoff policy and the units to keep running."
  type = object({
    base_s        = number
    cap_s         = number
    give_up_after = number
    units = list(object({
      name     = string
      version  = string
      replicas = number
    }))
  })
  default = {
    base_s        = 10
    cap_s         = 40
    give_up_after = 5
    units = [
      { name = "api", version = "v2", replicas = 2 },
      { name = "worker", version = "v1", replicas = 1 },
    ]
  }

  validation {
    condition     = var.desired.base_s > 0 && var.desired.give_up_after >= 1
    error_message = "base_s must be above 0 and give_up_after at least 1."
  }
}

variable "observed" {
  description = "What the last probe saw, per unit. A unit missing here was not seen at all."
  type = map(object({
    version  = string
    replicas = number
  }))
  default = {
    api    = { version = "v2", replicas = 2 }
    worker = { version = "v1", replicas = 1 }
  }
}

variable "failures" {
  description = "Failed repairs per unit since it was last in sync. Missing means 0."
  type        = map(number)
  default     = {}
}

variable "annotations" {
  description = "Free text an outside process writes per unit (an on-call note). Terraform sets it once and then leaves it alone."
  type        = map(string)
  default     = {}
}
