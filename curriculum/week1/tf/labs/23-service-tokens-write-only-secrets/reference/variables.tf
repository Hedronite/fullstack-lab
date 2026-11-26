variable "region" {
  description = "Region for the service secrets."
  type        = string
  default     = "us-east-1"
}

# Sensitive, and no default: the tokens come from TF_VAR_service_tokens, a secrets manager, or a
# sensitive HCP Terraform workspace variable, never from the code.
variable "service_tokens" {
  description = "API token per internal service, keyed by service name."
  type        = map(string)
  sensitive   = true
}
