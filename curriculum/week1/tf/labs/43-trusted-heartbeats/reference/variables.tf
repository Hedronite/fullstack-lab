variable "layout" {
  description = "The recorded layout the watchdog judges by: timeout_s, and for each worker the instance that is current and the key its heartbeats are tagged with. The keys are lab fixture keys, not real secrets."
  type = object({
    timeout_s = number
    workers = list(object({
      name     = string
      instance = string
      key      = string
    }))
  })
  sensitive = true
  default = {
    timeout_s = 30
    workers = [
      { name = "api", instance = "api-2", key = "lab-key-api-7f3a" },
      { name = "worker", instance = "worker-1", key = "lab-key-worker-91c2" },
    ]
  }

  validation {
    condition     = length(distinct([for w in var.layout.workers : w.name])) == length(var.layout.workers)
    error_message = "Each worker may appear only once in the layout."
  }
}

variable "heartbeats" {
  description = "Recorded heartbeats in arrival order. tag_ok records whether the heartbeat's tag verified under its worker's key (checked first); current records whether it names the instance the layout lists as current; running records whether that worker was up; seq is its sequence number and last_seq the last accepted seq of the current instance before it arrived."
  type = list(object({
    ts       = number
    worker   = string
    instance = string
    seq      = number
    last_seq = number
    tag_ok   = bool
    current  = bool
    running  = bool
  }))
  default = [
    { ts = 10, worker = "api", instance = "api-2", seq = 1, last_seq = 0, tag_ok = true, current = true, running = true },
    { ts = 15, worker = "worker", instance = "worker-1", seq = 1, last_seq = 0, tag_ok = true, current = true, running = true },
    { ts = 20, worker = "api", instance = "api-1", seq = 2, last_seq = 1, tag_ok = true, current = false, running = true },
    { ts = 25, worker = "api", instance = "api-2", seq = 2, last_seq = 1, tag_ok = false, current = true, running = true },
    { ts = 30, worker = "api", instance = "api-1", seq = 3, last_seq = 1, tag_ok = false, current = false, running = true },
    { ts = 35, worker = "api", instance = "api-2", seq = 1, last_seq = 1, tag_ok = true, current = true, running = true },
    { ts = 40, worker = "worker", instance = "worker-1", seq = 1, last_seq = 1, tag_ok = true, current = true, running = false },
    { ts = 45, worker = "api", instance = "api-2", seq = 2, last_seq = 1, tag_ok = true, current = true, running = true },
  ]

  validation {
    condition = alltrue([for h in var.heartbeats : (
      h.ts >= 0 && h.seq >= 1 && h.last_seq >= 0 && h.seq == floor(h.seq) && h.last_seq == floor(h.last_seq)
    )])
    error_message = "Every heartbeat must have ts at or after 0, a whole seq of at least 1, and a whole last_seq of at least 0."
  }
}
