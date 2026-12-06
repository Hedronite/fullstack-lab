variable "policy" {
  description = "Flap policy: the recent window in whole seconds, and how many automatic actions inside it count as flapping."
  type = object({
    window  = number
    flap_at = number
  })
  default = { window = 60, flap_at = 3 }

  validation {
    # A window of zero seconds sees nothing, and a threshold of one calls every single repair flapping.
    condition = (var.policy.window >= 1 && floor(var.policy.window) == var.policy.window &&
      var.policy.flap_at >= 2 && var.policy.flap_at <= 10 &&
    floor(var.policy.flap_at) == var.policy.flap_at)
    error_message = "policy.window must be a whole number of seconds of at least 1, and policy.flap_at a whole number from 2 to 10."
  }
}

variable "actions" {
  description = "Automatic actions from the log: t in whole seconds on one clock, action (restart or rollback), and the reason the restarter wrote."
  type = list(object({
    t      = number
    action = string
    reason = string
  }))
  default = []
}

variable "now" {
  description = "The time to read the log at, on the same clock as t. Passed in, never read from a hidden clock."
  type        = number
}
