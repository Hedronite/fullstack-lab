variable "release" {
  description = "The version being rolled out and the stable version it replaces."
  type = object({
    version = string
    stable  = string
  })
}

variable "steps" {
  description = "Traffic percentages the new version takes at each step."
  type        = list(number)
  default     = [10, 50, 100]

  # TODO 1: nothing stops a list such as [10, 50], which can never promote. Add a validation block:
  # the steps rise strictly from above 0 and end at exactly 100.
}

variable "step" {
  description = "The current step, 1-based."
  type        = number
  default     = 1
}

variable "aborted" {
  description = "True once the rollout has aborted: all traffic returns to the stable version."
  type        = bool
  default     = false
}
