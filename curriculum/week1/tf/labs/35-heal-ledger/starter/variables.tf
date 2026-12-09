variable "incidents" {
  description = "Incidents paired from a reconciler's own record: start = the opening repair ts, converged = the next converged ts (null while open), needs_human = a needs_human came before converged (or before the record ended), record_end = the last ts in that record."
  type = list(object({
    capture     = string
    unit        = string
    start       = number
    converged   = optional(number)
    needs_human = optional(bool, false)
    record_end  = number
  }))
  default = [
    { capture = "heal", unit = "api", start = 0, converged = 10, record_end = 10 },
    { capture = "liar", unit = "api", start = 0, converged = 30, record_end = 30 },
    { capture = "relapse", unit = "api", start = 0, converged = 40, record_end = 101 },
    { capture = "relapse", unit = "api", start = 100, record_end = 101 },
    { capture = "stuck", unit = "api", start = 0, needs_human = true, record_end = 115 },
    { capture = "humanfixed", unit = "api", start = 0, converged = 300, needs_human = true, record_end = 300 },
  ]

  validation {
    condition     = alltrue([for i in var.incidents : i.record_end >= i.start && (i.converged == null ? true : i.converged >= i.start)])
    error_message = "An incident cannot end before it starts."
  }
}
