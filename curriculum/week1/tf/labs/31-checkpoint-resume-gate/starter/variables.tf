variable "policy" {
  description = "How many checkpoint versions to keep and how many times one run may roll back after a diverged step."
  type = object({
    keep          = number
    max_rollbacks = number
  })
  default = { keep = 3, max_rollbacks = 2 }

  # TODO 1: any keep and any max_rollbacks are accepted, so one kept version or a rollback count of 50
  # passes. Refuse keep below 2 and max_rollbacks outside 0..5 (whole numbers only).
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
