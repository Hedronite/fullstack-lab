variable "layout" {
  description = "Watchdog timing: a live worker is hung after period_s x failure_threshold seconds without a heartbeat; a worker that is still starting gets startup_grace_s seconds for its first heartbeat."
  type = object({
    period_s          = number
    failure_threshold = number
    startup_grace_s   = number
  })
  default = { period_s = 10, failure_threshold = 3, startup_grace_s = 60 }

  validation {
    condition = (var.layout.period_s >= 1 && floor(var.layout.period_s) == var.layout.period_s &&
      var.layout.failure_threshold >= 1 && floor(var.layout.failure_threshold) == var.layout.failure_threshold &&
    var.layout.startup_grace_s > var.layout.period_s * var.layout.failure_threshold)
    error_message = "layout.period_s and layout.failure_threshold must be whole numbers of at least 1, and layout.startup_grace_s must be greater than period_s x failure_threshold."
  }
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
