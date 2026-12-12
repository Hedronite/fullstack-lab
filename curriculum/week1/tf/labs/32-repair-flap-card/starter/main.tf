locals {
  p = var.policy

  # A line counts only if its action is one the restarter performs and its reason is not empty.
  readable   = [for a in var.actions : a if contains(["restart", "rollback"], a.action) && trimspace(a.reason) != ""]
  unreadable = length(var.actions) - length(local.readable)
  future     = [for a in local.readable : a if a.t > var.now]

  # TODO 2: the window is ignored, so every action on record counts as recent. Count only actions
  # no older than policy.window seconds (an action exactly window seconds old still counts).
  in_window = local.readable

  last_t      = length(local.readable) > 0 ? max([for a in local.readable : a.t]...) : -1
  last        = try(reverse([for a in local.readable : a if a.t == local.last_t])[0], null)
  last_action = try(local.last.action, "")
  last_reason = try(local.last.reason, "")
  last_age    = var.now - local.last_t

  state = (local.unreadable > 0 || length(local.future) > 0 ? "unknown" :
    length(local.readable) == 0 ? "quiet" :
    # TODO 3: flapping starts at flap_at actions, not one more.
    length(local.in_window) > local.p.flap_at ? "flapping" :
  length(local.in_window) >= 1 ? "acting" : "settled")

  next_action = {
    quiet    = "none"
    acting   = "watch"
    settled  = "none"
    flapping = "escalate"
    unknown  = "investigate"
  }[local.state]

  aria_live = contains(["flapping", "unknown"], local.state) ? "assertive" : "polite"

  # TODO 4: the reason is dropped. Every card after the first automatic action names the last action,
  # its reason and its age.
  last_line = "last ${local.last_action} ${local.last_age}s ago"
  message = (local.state == "unknown" ? "${local.unreadable} unreadable line(s) and ${length(local.future)} action(s) dated after now; the record cannot be trusted" :
    local.state == "quiet" ? "no automatic action is on record; this is not a health reading" :
    local.state == "flapping" ? "${length(local.in_window)} automatic actions in the last ${local.p.window}s; self-repair is not holding, a person must look; ${local.last_line}" :
  local.last_line)
}

# The panel gate. Planning fails when the card needs a person: flapping or an untrustworthy record.
resource "terraform_data" "panel_gate" {
  input = { state = local.state, message = local.message }

  lifecycle {
    postcondition {
      condition     = contains(["quiet", "acting", "settled"], self.input.state)
      error_message = "The panel needs a person: self-repair is flapping, or the action record is unreadable (state flapping or unknown)."
    }
  }
}

output "state" {
  value = local.state
}

output "next_action" {
  value = local.next_action
}

output "aria_live" {
  value = local.aria_live
}

output "message" {
  value = local.message
}

output "total" {
  description = "Readable automatic actions on record, old ones included."
  value       = length(local.readable)
}

output "in_window" {
  description = "Readable automatic actions no older than policy.window seconds."
  value       = length(local.in_window)
}
