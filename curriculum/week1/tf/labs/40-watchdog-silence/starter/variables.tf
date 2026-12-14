variable "layout" {
  description = "Watchdog timing: a live worker is hung after period_s x failure_threshold seconds without a heartbeat; a worker that is still starting gets startup_grace_s seconds for its first heartbeat."
  type = object({
    period_s          = number
    failure_threshold = number
    startup_grace_s   = number
  })
  default = { period_s = 10, failure_threshold = 3, startup_grace_s = 60 }
}

variable "workers" {
  description = "The workers the watchdog watches, keyed by name. phase is starting (no heartbeat yet) or live; silent_s is the seconds since the worker started (starting) or since its last heartbeat (live)."
  type = map(object({
    phase    = string
    silent_s = number
  }))
  default = {
    api     = { phase = "live", silent_s = 5 }
    indexer = { phase = "starting", silent_s = 40 }
  }

  validation {
    condition     = alltrue([for w in values(var.workers) : contains(["starting", "live"], w.phase)])
    error_message = "Each worker phase must be starting or live."
  }
}
