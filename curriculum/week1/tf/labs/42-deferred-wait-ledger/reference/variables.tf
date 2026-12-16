variable "waits" {
  description = "Waits opened by deferrals in a recorded healing pass, in the order they opened. opened = the ts of the replica's defer line; replaced_at = the ts of its later replace line (null if none); recovered_at = the ts the plan shows it ready again while still deferred (null if none); record_end = the last ts in the plan."
  type = list(object({
    replica      = string
    opened       = number
    replaced_at  = optional(number)
    recovered_at = optional(number)
    record_end   = number
  }))
  default = [
    { replica = "replica-b", opened = 10, recovered_at = 25, record_end = 90 },
    { replica = "replica-c", opened = 10, replaced_at = 60, record_end = 90 },
    { replica = "replica-d", opened = 40, record_end = 90 },
    { replica = "replica-a", opened = 70, record_end = 90 },
  ]

  validation {
    condition = alltrue([for w in var.waits : (
      w.opened >= 0 && w.record_end >= w.opened &&
      (w.replaced_at == null ? true : w.replaced_at >= w.opened && w.replaced_at <= w.record_end) &&
      (w.recovered_at == null ? true : w.recovered_at >= w.opened && w.recovered_at <= w.record_end)
    )])
    error_message = "Every wait must open at or after 0, end no earlier than it opened, and end no later than its record_end; record_end must not be before opened."
  }
}

variable "ledger_id" {
  description = "The id of the wait ledger record that an earlier tool wrote and that this configuration adopts with an import block, so the record keeps its identity instead of being created again."
  type        = string
  default     = "7d3e9a10-4b2c-4f6e-9a51-000000000042"

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.ledger_id))
    error_message = "ledger_id must be the UUID of an existing terraform_data record."
  }
}
