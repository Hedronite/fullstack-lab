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
    replace_triggered_by  = [terraform_data.release]
  }
}

locals {
  split = [for i, w in var.steps : { step = i + 1, canary = w, stable = 100 - w }]
  now   = local.split[var.step - 1]
}

output "split" {
  description = "Each step's traffic split: the new version's share and what the stable version keeps."
  value       = local.split
}

output "serving" {
  description = "Who takes how much traffic now. An abort sends everything back to the stable version."
  value = tomap(var.aborted ? { (var.release.stable) = 100 } : (
    local.now.canary == 100 ? { (var.release.version) = 100 } :
    { (var.release.stable) = local.now.stable, (var.release.version) = local.now.canary }
  ))
}

output "canary_id" {
  value = terraform_data.canary.id
}
