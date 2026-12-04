resource "terraform_data" "worker" {
  input = {
    name     = var.name
    position = var.position
    tags     = var.tags
  }
}
