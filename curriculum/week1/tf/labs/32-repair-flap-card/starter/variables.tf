variable "policy" {
  description = "Flap policy: the recent window in whole seconds, and how many automatic actions inside it count as flapping."
  type = object({
    window  = number
    flap_at = number
  })
  default = { window = 60, flap_at = 3 }

  # TODO 1: any window and any flap_at are accepted, so a zero-second window or a threshold of 1 passes.
  # Refuse window below 1 and flap_at outside 2..10 (whole numbers only).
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
