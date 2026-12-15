variable "layout" {
  description = "Service layout: replicas in total, the availability floor min_available, and min_ready_s, the seconds a newly ready replica must stay ready before it counts as available."
  type = object({
    replicas      = number
    min_available = number
    min_ready_s   = number
  })
  default = { replicas = 4, min_available = 3, min_ready_s = 10 }

  validation {
    condition = (var.layout.replicas >= 1 && floor(var.layout.replicas) == var.layout.replicas &&
      var.layout.min_available >= 1 && floor(var.layout.min_available) == var.layout.min_available &&
      var.layout.min_available <= var.layout.replicas &&
    var.layout.min_ready_s >= 0)
    error_message = "layout.replicas and layout.min_available must be whole numbers of at least 1, layout.min_available must not exceed layout.replicas, and layout.min_ready_s must not be negative."
  }
}

variable "snapshot" {
  description = "One scheduling pass. replicas maps each replica name to its state (available, ready_waiting, unready or starting) and ready_for_s, the seconds it has been ready. queue lists the replicas waiting for replacement, in request order."
  type = object({
    replicas = map(object({
      state       = string
      ready_for_s = number
    }))
    queue = list(string)
  })
  default = {
    replicas = {
      web-0 = { state = "available", ready_for_s = 600 }
      web-1 = { state = "available", ready_for_s = 600 }
      web-2 = { state = "available", ready_for_s = 600 }
      web-3 = { state = "available", ready_for_s = 600 }
    }
    queue = ["web-0", "web-1", "web-2"]
  }

  validation {
    condition = (alltrue([for r in values(var.snapshot.replicas) : contains(["available", "ready_waiting", "unready", "starting"], r.state)]) &&
    alltrue([for name in var.snapshot.queue : contains(keys(var.snapshot.replicas), name)]))
    error_message = "Each replica state must be available, ready_waiting, unready or starting, and every queued name must be a replica in the snapshot."
  }
}
