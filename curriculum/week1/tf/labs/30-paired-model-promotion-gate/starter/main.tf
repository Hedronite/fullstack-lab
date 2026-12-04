locals {
  p = var.policy

  # One answer per id and model (the first stands).
  serving   = { for r in var.predictions : r.id => r.answer... if r.model == local.p.serving }
  candidate = { for r in var.predictions : r.id => r.answer... if r.model == local.p.candidate }

  # TODO 2: every request the candidate answered is scored, and a missing serving answer counts as
  # wrong. Score only requests both models answered (and that have a label).
  scored = [for id, c in local.candidate : {
    s = lookup(local.serving, id, [""])[0], c = c[0], label = var.labels[id]
  } if contains(keys(var.labels), id)]
  n = length(local.scored)

  # TODO 3: two different wrong answers count as a loss for the candidate.
  wins   = length([for r in local.scored : r if r.c == r.label && r.s != r.label])
  losses = length([for r in local.scored : r if r.c != r.label && r.s != r.c])

  verdict = (local.n < local.p.min_items ? "insufficient" :
  100 * local.losses > 100 * local.wins + local.p.max_regress_pct * local.n ? "bad" : "good")
}

# The promotion gate.
resource "terraform_data" "promotion_gate" {
  input = { candidate = local.p.candidate, verdict = local.verdict }

  lifecycle {
    postcondition {
      # TODO 4: an insufficient verdict lets the plan through. Only good may promote.
      condition     = self.input.verdict != "bad"
      error_message = "Promotion needs a good verdict on the shared, labelled requests; this candidate is bad or the evidence is insufficient."
    }
  }
}

output "pairs" {
  description = "Scored requests and the two discordant counts."
  value       = { paired = local.n, wins = local.wins, losses = local.losses }
}

output "verdict" {
  value = local.verdict
}
