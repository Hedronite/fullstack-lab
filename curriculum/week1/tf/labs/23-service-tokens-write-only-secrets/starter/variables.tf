variable "region" {
  description = "Region for the service secrets."
  type        = string
  default     = "us-east-1"
}

# TODO(task 1): these are API tokens. As written, plan output can show them, and a run that
#               forgets to supply them quietly uses the ones in the code.
variable "service_tokens" {
  description = "API token per internal service, keyed by service name."
  type        = map(string)
  default = {
    billing = "hx-lab23-not-a-real-token-billing"
    search  = "hx-lab23-not-a-real-token-search"
  }
}
