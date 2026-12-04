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

  validation {
    # Steps rise strictly from above 0 and end at exactly 100; a list that stops short can never promote.
    condition = (
      length(var.steps) > 0 && var.steps[0] > 0 && var.steps[length(var.steps) - 1] == 100 &&
      alltrue([for i in range(1, length(var.steps)) : var.steps[i] > var.steps[i - 1]])
    )
    error_message = "steps must rise strictly from above 0 and end at 100."
  }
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
