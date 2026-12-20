# Which boards page a person. A board reports user_impact and attention separately.
# Whether it pages is decided by the policy: the short list of (user_impact, attention)
# pairs on which a board may page. A pair that is not on the list never pages, so a
# finished repair (unaffected, none) and an open deferral (unaffected, watch) do not.
locals {
  policy_pairs = [for p in var.policy : "${p.user_impact}/${p.attention}"]

  verdicts = [for b in var.boards : {
    name        = b.name
    user_impact = b.user_impact
    attention   = b.attention
    pages       = contains(local.policy_pairs, "${b.user_impact}/${b.attention}")
  }]

  lines = [for v in local.verdicts : (
    v.pages
    ? "page board=${v.name} user_impact=${v.user_impact} attention=${v.attention}"
    : "quiet board=${v.name} user_impact=${v.user_impact} attention=${v.attention}"
  )]

  summary = {
    boards = length(local.verdicts)
    pages  = length([for v in local.verdicts : v if v.pages])
    quiet  = length([for v in local.verdicts : v if !v.pages])
  }

  # Available units: the floor minus the units hung and not yet restarted.
  # A deferred replica is still serving and is not subtracted.
  available = var.floor - var.hung_units
}

resource "terraform_data" "board_policy" {
  input = local.summary

  lifecycle {
    postcondition {
      condition     = self.output.pages + self.output.quiet == self.output.boards
      error_message = "pages + quiet must equal boards: every board either pages a person or stays quiet."
    }
  }
}

output "boards" {
  description = "One line per board, in order: page, or quiet when its (user_impact, attention) pair is not in the policy."
  value       = local.lines
}

output "summary" {
  description = "How many boards were read, how many page a person, and how many stay quiet."
  value       = local.summary
}

output "available" {
  description = "Units available: the floor minus the units hung and not yet restarted."
  value       = local.available
}
