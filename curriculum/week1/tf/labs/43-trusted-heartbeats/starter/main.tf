# Which heartbeats the watchdog believed. A heartbeat is judged in a fixed order:
# the tag first (bad_tag), then whether it names the current instance (wrong_instance),
# then whether the worker is up (not_running), then whether its seq is fresh (replayed).
# Only an accepted heartbeat may move the worker's silence deadline.
locals {
  verdicts = [for i, h in var.heartbeats : {
    index    = i
    ts       = h.ts
    worker   = h.worker
    instance = h.instance
    seq      = h.seq
    verdict = (
      # TODO 2: the tag is checked first; a heartbeat whose tag does not verify is bad_tag,
      # whatever instance it names.
      !h.current ? "wrong_instance" :
      !h.tag_ok ? "bad_tag" :
      !h.running ? "not_running" :
      h.seq < h.last_seq ? "replayed" :  # TODO 3: a seq equal to the last accepted seq is a replay too
      "accept"
    )
  }]

  lines = [for v in local.verdicts : (
    v.verdict == "accept"
    ? "accept ts=${v.ts} worker=${v.worker} instance=${v.instance} seq=${v.seq}"
    : "reject ts=${v.ts} worker=${v.worker} instance=${v.instance} seq=${v.seq} reason=${v.verdict}"
  )]

  count_of = { for r in ["bad_tag", "wrong_instance", "not_running", "replayed"] :
    r => length([for v in local.verdicts : v if v.verdict == r])
  }

  summary = {
    heartbeats = length(local.verdicts)
    accepted   = length([for v in local.verdicts : v if v.verdict == "accept"])
    rejected   = length([for v in local.verdicts : v if v.verdict != "accept"])
    by_reason  = local.count_of
  }

  # TODO 4: the worker keys must not leave the configuration in clear; report only each key's length.
  keys = { for w in nonsensitive(var.layout).workers : w.name => w.key }
}

resource "terraform_data" "verdicts" {
  input = local.summary

  lifecycle {
    postcondition {
      condition     = self.output.accepted + self.output.rejected == self.output.heartbeats
      error_message = "accepted + rejected must equal heartbeats: every heartbeat is either believed or rejected with a reason."
    }
  }
}

output "heartbeats" {
  description = "One line per heartbeat, in arrival order: accept, or reject with the first reason that applies."
  value       = local.lines
}

output "summary" {
  description = "How many heartbeats arrived, how many were accepted, and how many were rejected, split by reason."
  value       = local.summary
}

# TODO 4: this output publishes every worker key in clear.
output "keys" {
  description = "Each worker's heartbeat key, by worker."
  value       = local.keys
}
