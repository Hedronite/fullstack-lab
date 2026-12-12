variable "policy" {
  description = "How many checkpoint versions to keep and how many times one run may roll back after a diverged step."
  type = object({
    keep          = number
    max_rollbacks = number
  })
  default = { keep = 3, max_rollbacks = 2 }

  validation {
    # One kept version leaves nothing to roll back to, and an unbounded rollback count loops forever
    # on a divergence that repeats.
    condition = (var.policy.keep >= 2 && floor(var.policy.keep) == var.policy.keep &&
      var.policy.max_rollbacks >= 0 && var.policy.max_rollbacks <= 5 &&
    floor(var.policy.max_rollbacks) == var.policy.max_rollbacks)
    error_message = "policy.keep must be a whole number of at least 2, and policy.max_rollbacks a whole number from 0 to 5."
  }
}

variable "checkpoints" {
  description = "Checkpoints found on disk: step, running sum, loss as the job printed it, and the 16-hex-digit check it wrote."
  type = list(object({
    step  = number
    sum   = number
    loss  = string
    check = string
  }))
}

variable "rollbacks" {
  description = "Rollbacks this run has already made after a diverged step."
  type        = number
  default     = 0
}
