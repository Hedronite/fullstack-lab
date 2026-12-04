variable "policy" {
  description = "The serving model, the candidate, the net share of scored requests the candidate may lose (percentage points), and the least number of scored requests."
  type = object({
    serving         = string
    candidate       = string
    max_regress_pct = number
    min_items       = number
  })
  default = { serving = "m1", candidate = "m2", max_regress_pct = 1, min_items = 20 }

  validation {
    # A model compared with itself can never lose, so every promotion would pass.
    condition     = var.policy.serving != var.policy.candidate
    error_message = "policy.serving and policy.candidate must be different models."
  }
}

variable "predictions" {
  description = "Answers recorded in shadow mode, both models mixed: id, model, answer."
  type = list(object({
    id     = string
    model  = string
    answer = string
  }))
}

variable "labels" {
  description = "The correct answer for each labelled request id."
  type        = map(string)
}
