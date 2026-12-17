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
      !h.tag_ok ? "bad_tag" :
      !h.current ? "wrong_instance" :
      !h.running ? "not_running" :
      h.seq <= h.last_seq ? "replayed" :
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

  # The worker keys never leave the configuration in clear: only the key length is reported
  # (a length is not the key, so it is taken from the layout without the sensitive mark).
  key_lengths = { for w in nonsensitive(var.layout).workers : w.name => length(w.key) }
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

output "key_lengths" {
  description = "Length of each worker's heartbeat key, by worker. The keys themselves are not exported."
  value       = local.key_lengths
}
