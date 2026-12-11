# The release record: its input changes whenever a new version is rolled out.
resource "terraform_data" "release" {
  input = var.release.version
}

# The canary slot. Its own arguments never change, so without a trigger Terraform would keep the
# old slot for a new release. replace_triggered_by replaces it whenever the release record changes,
# and create_before_destroy makes the new slot exist before the old one goes away.
resource "terraform_data" "canary" {
  input = "canary-slot"

  lifecycle {
    create_before_destroy = true
    # TODO 4: a new release keeps the old slot, because nothing in this block changes. Replace the slot
    # whenever the release record changes.
  }
}

locals {
  split = [for i, w in var.steps : { step = i + 1, canary = w, stable = 100 }] # TODO 2: what does stable keep?
  now   = local.split[var.step - 1]
}

output "split" {
  description = "Each step's traffic split: the new version's share and what the stable version keeps."
  value       = local.split
}

output "serving" {
  description = "Who takes how much traffic now. An abort sends everything back to the stable version."
  # TODO 3: var.aborted is ignored. An aborted rollout must send all traffic back to the stable version.
  value = tomap((
    local.now.canary == 100 ? { (var.release.version) = 100 } :
    { (var.release.stable) = local.now.stable, (var.release.version) = local.now.canary }
  ))
}

output "canary_id" {
  value = terraform_data.canary.id
}
