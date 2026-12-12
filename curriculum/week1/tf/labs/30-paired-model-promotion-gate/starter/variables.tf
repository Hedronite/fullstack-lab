variable "policy" {
  description = "The serving model, the candidate, the net share of scored requests the candidate may lose (percentage points), and the least number of scored requests."
  type = object({
    serving         = string
    candidate       = string
    max_regress_pct = number
    min_items       = number
  })
  default = { serving = "m1", candidate = "m2", max_regress_pct = 1, min_items = 20 }

  # TODO 1: a policy whose serving and candidate name the same model is accepted. Refuse it.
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
