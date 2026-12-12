locals {
  # Every incident counts. One still open when its record ends is right-censored: its age is a lower bound.
  closed = [for i in var.incidents : i if i.converged != null]
  open   = [for i in var.incidents : i if i.converged == null]

  # A closed incident with a needs_human before its converged was healed by a person, not by the loop.
  human = [for i in local.closed : i if i.needs_human]
  self  = [for i in local.closed : i if !i.needs_human]

  # Headline: the median of self-heals (numeric sort via zero-padded strings), never the mean.
  self_s = [for i in local.self : i.converged - i.start]
  sorted = [for s in sort([for d in local.self_s : format("%012d", d)]) : tonumber(s)]
  n      = length(local.sorted)
  middle = local.n == 0 ? [] : slice(local.sorted, floor((local.n - 1) / 2), floor(local.n / 2) + 1)
  median = length(local.middle) == 0 ? null : sum(local.middle) / length(local.middle)

  report = {
    incidents          = length(var.incidents)
    closed             = length(local.closed)
    open               = length(local.open)
    self_healed        = length(local.self)
    human_healed       = length(local.human)
    median_self_heal_s = local.median
    open_at_least_s    = [for i in local.open : i.record_end - i.start]
  }
}

# The incident set as recorded.
resource "terraform_data" "incidents" {
  input = var.incidents
}

# The published report. A new incident set is a new report: replace it rather than edit the old one in place.
resource "terraform_data" "report" {
  # Counts and open ages only (whole seconds); the headline median is in the report output.
  input = jsonencode({ for k, v in local.report : k => v if k != "median_self_heal_s" })

  lifecycle {
    replace_triggered_by = [terraform_data.incidents]
  }
}

output "report" {
  value = local.report
}

output "waiting_on_human" {
  value = [for i in local.open : i.capture if i.needs_human]
}

output "report_id" {
  value = terraform_data.report.id
}
