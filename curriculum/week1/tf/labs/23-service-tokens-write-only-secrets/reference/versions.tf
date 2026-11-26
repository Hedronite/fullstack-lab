terraform {
  # Write-only arguments (secret_string_wo) need Terraform 1.11 or later.
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.71.0"
    }
  }
}

provider "aws" {
  region = var.region
}
