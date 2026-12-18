# A wait ledger: how long each deferred replica waited, and how its wait ended.
# A wait ends as recovered when the replica became ready again while still deferred and no later
# than its replacement; it ends as replaced when it was replaced without recovering first; a wait
# with neither end is still waiting when the record ends, and its age is a lower bound ("at least").
locals {
  by_key  = { for i, w in var.waits : format("%012d|%s|%04d", w.opened, w.replica, i) => w }
  ordered = [for k in sort(keys(local.by_key)) : local.by_key[k]]

  waits = [for w in local.ordered : {
    replica = w.replica
    opened  = w.opened
    # TODO 2: a replica that recovered on its own while still deferred is never replaced, so a
    # recovery no later than the replacement ends the wait as recovered, not replaced.
    ended = (
      w.replaced_at != null ? "replaced" :
      w.recovered_at != null ? "recovered" :
      "still_waiting"
    )
    ended_at = (
      w.replaced_at != null ? w.replaced_at :
      w.recovered_at != null ? w.recovered_at :
      w.record_end
    )
  }]

  lines = [for x in local.waits : (
    x.ended == "still_waiting"
    ? "${x.replica} defer ${x.opened} still_waiting at_least ${x.ended_at - x.opened}"
    : "${x.replica} defer ${x.opened} ${x.ended} ${x.ended_at} wait ${x.ended_at - x.opened}"
  )]

  replaced_wait_s  = [for x in local.waits : x.ended_at - x.opened if x.ended == "replaced"]
  recovered_wait_s = [for x in local.waits : x.ended_at - x.opened if x.ended == "recovered"]
  # TODO 3: a wait still open when the record ends is still waiting, with an "at least" age;
  # keep it in the report instead of dropping it.
  still_waiting_at_least_s = []

  report = {
    deferrals                = length(local.waits)
    replaced                 = length([for x in local.waits : x if x.ended == "replaced"])
    recovered                = length([for x in local.waits : x if x.ended == "recovered"])
    still_waiting            = length([for x in local.waits : x if x.ended == "still_waiting"])
    replaced_wait_s          = local.replaced_wait_s
    recovered_wait_s         = local.recovered_wait_s
    still_waiting_at_least_s = local.still_waiting_at_least_s
  }
}

# TODO 4: the ledger record an earlier tool wrote already exists, with the id in var.ledger_id.
# Adopt it with an import block instead of creating a new record.

resource "terraform_data" "ledger" {
  input = local.report

  lifecycle {
    postcondition {
      condition     = self.output.replaced + self.output.recovered + self.output.still_waiting == self.output.deferrals
      error_message = "replaced + recovered + still_waiting must equal deferrals: every wait ends one way or is still waiting."
    }
  }
}

output "waits" {
  description = "One line per wait, ordered by when it opened, then by replica."
  value       = local.lines
}

output "report" {
  description = "Deferrals, and how many waits were replaced, recovered or are still waiting, with wait seconds split by how the wait ended."
  value       = local.report
}

output "ledger_id" {
  description = "The id of the ledger record after apply."
  value       = terraform_data.ledger.id
}
