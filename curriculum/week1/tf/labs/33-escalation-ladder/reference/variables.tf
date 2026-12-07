variable "policy" {
  description = "Budgets: intensity is how many restarts one worker gets inside its window; parent_intensity is how many group restarts the parent gets inside its own window."
  type = object({
    intensity        = number
    parent_intensity = number
  })
  default = { intensity = 2, parent_intensity = 2 }

  validation {
    # A budget of zero means the first exit escalates or abandons at once: that is no budget at all.
    condition = (var.policy.intensity >= 1 && var.policy.intensity <= 10 &&
      floor(var.policy.intensity) == var.policy.intensity &&
      var.policy.parent_intensity >= 1 && var.policy.parent_intensity <= 10 &&
    floor(var.policy.parent_intensity) == var.policy.parent_intensity)
    error_message = "policy.intensity and policy.parent_intensity must be whole numbers from 1 to 10."
  }
}

variable "workers" {
  description = "The group in start order. The parent starts them left to right and stops them right to left."
  type        = list(string)
  default     = ["db", "indexer", "api"]
}

variable "window" {
  description = "Restarts already in each worker's own incident window (a worker missing from the map has 0)."
  type        = map(number)
  default     = {}
}

variable "parent_window" {
  description = "Group restarts already in the parent's own window."
  type        = number
  default     = 0
}

variable "down" {
  description = "Workers that are already down when the exit arrives (they are not stopped again)."
  type        = list(string)
  default     = []
}

variable "exited" {
  description = "The worker whose exit is being decided."
  type        = string
}
