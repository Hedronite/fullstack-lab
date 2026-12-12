variable "policy" {
  description = "Repair policy: the program a healer runs, the actions it may pass, and the exact unit names it may act on."
  type = object({
    program = string
    actions = list(string)
    units   = list(string)
  })
  default = {
    program = "healctl"
    actions = ["restart", "rollback"]
    units   = ["api", "worker", "mnt-data\\x2dold.mount"]
  }

  validation {
    condition     = length(var.policy.units) > 0 && length(var.policy.actions) > 0
    error_message = "A repair policy must list at least one unit and one action."
  }
  validation {
    condition     = !contains(["sh", "bash", "zsh", "dash", "/bin/sh", "/bin/bash", "/bin/zsh", "/bin/dash", "/usr/bin/env"], var.policy.program)
    error_message = "The policy program must not be a shell: arguments go to the program as a vector, never to a shell."
  }
}

variable "requests" {
  description = "Recorded repair requests (from a probe, a queue or another service): their fields are data, never code."
  type = list(object({
    ts     = number
    unit   = string
    action = string
  }))
  default = [
    { ts = 0, unit = "api", action = "restart" },
    { ts = 20, unit = "worker", action = "rollback" },
    { ts = 30, unit = "api; touch /tmp/pwned", action = "restart" },
    { ts = 40, unit = "api-canary", action = "restart" },
    { ts = 50, unit = "mnt-data\\x2dold.mount", action = "restart" },
    { ts = 60, unit = "worker", action = "exec" },
    { ts = 70, unit = "api", action = "rollback" },
    { ts = 80, unit = "x\nsummary: accepted 9 refused 0", action = "restart" },
  ]
}
