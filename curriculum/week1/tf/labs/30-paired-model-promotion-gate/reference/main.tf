locals {
  p = var.policy

  # One answer per id and model (the first stands).
  serving   = { for r in var.predictions : r.id => r.answer... if r.model == local.p.serving }
  candidate = { for r in var.predictions : r.id => r.answer... if r.model == local.p.candidate }

  # Only a request both models answered, and that has a label, is scored. A missing answer is not
  # a wrong answer: it is left out.
  scored = [for id, s in local.serving : {
    s = s[0], c = local.candidate[id][0], label = var.labels[id]
  } if contains(keys(local.candidate), id) && contains(keys(var.labels), id)]
  n = length(local.scored)

  # Wins and losses are the requests where exactly one model was right. Two different wrong
  # answers are both wrong, not a loss.
  wins   = length([for r in local.scored : r if r.c == r.label && r.s != r.label])
  losses = length([for r in local.scored : r if r.s == r.label && r.c != r.label])

  verdict = (local.n < local.p.min_items ? "insufficient" :
  100 * local.losses > 100 * local.wins + local.p.max_regress_pct * local.n ? "bad" : "good")
}

# The promotion gate. Planning fails unless the paired evidence says good.
resource "terraform_data" "promotion_gate" {
  input = { candidate = local.p.candidate, verdict = local.verdict }

  lifecycle {
    postcondition {
      condition     = self.input.verdict == "good"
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
