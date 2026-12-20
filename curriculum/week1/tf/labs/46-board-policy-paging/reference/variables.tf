variable "floor" {
  description = "The availability floor: the smallest number of units that must keep serving. A whole number of at least 1."
  type        = number
  default     = 3

  validation {
    condition     = var.floor >= 1 && floor(var.floor) == var.floor
    error_message = "floor must be a whole number of at least 1."
  }
}

variable "hung_units" {
  description = "Units hung and not yet restarted. Each one is lost capacity."
  type        = number
  default     = 1

  validation {
    condition     = var.hung_units >= 0 && floor(var.hung_units) == var.hung_units
    error_message = "hung_units must be a whole number of at least 0."
  }
}

variable "deferred_replicas" {
  description = "Replicas whose replacement was deferred to keep the floor. They are still serving."
  type        = number
  default     = 1

  validation {
    condition     = var.deferred_replicas >= 0 && floor(var.deferred_replicas) == var.deferred_replicas
    error_message = "deferred_replicas must be a whole number of at least 0."
  }
}

variable "policy" {
  description = "The pairs of (user_impact, attention) on which a board may page a person."
  type = list(object({
    user_impact = string
    attention   = string
  }))
  default = [
    { user_impact = "degraded", attention = "act" },
    { user_impact = "users_affected", attention = "act" },
    { user_impact = "unknown", attention = "investigate" },
  ]

  validation {
    condition = alltrue([
      for p in var.policy :
      contains(["unaffected", "degraded", "users_affected", "unknown"], p.user_impact) &&
      contains(["none", "watch", "act", "investigate"], p.attention)
    ])
    error_message = "every policy pair must use a known user_impact (unaffected, degraded, users_affected, unknown) and attention (none, watch, act, investigate)."
  }
}

variable "boards" {
  description = "Board readings, one per board, each with its user_impact and attention."
  type = list(object({
    name        = string
    user_impact = string
    attention   = string
  }))
  default = [
    { name = "week", user_impact = "unaffected", attention = "none" },
    { name = "deferral", user_impact = "unaffected", attention = "watch" },
    { name = "hang", user_impact = "degraded", attention = "act" },
    { name = "gave-up", user_impact = "users_affected", attention = "act" },
    { name = "untrusted", user_impact = "unknown", attention = "investigate" },
    { name = "odd", user_impact = "degraded", attention = "watch" },
  ]

  validation {
    condition     = length(distinct([for b in var.boards : b.name])) == length(var.boards)
    error_message = "board names must be unique."
  }

  validation {
    condition = alltrue([
      for b in var.boards :
      contains(["unaffected", "degraded", "users_affected", "unknown"], b.user_impact) &&
      contains(["none", "watch", "act", "investigate"], b.attention)
    ])
    error_message = "every board must use a known user_impact (unaffected, degraded, users_affected, unknown) and attention (none, watch, act, investigate)."
  }
}
