# Hedronite lab 23 (service tokens and write-only secrets) grader.
# Offline by construction: mock_provider means no cloud credentials, no cloud calls, no cost.
# Needs Terraform >= 1.11 (write-only arguments) and >= 1.7 for mock_provider.
#
# The run passes two throwaway tokens, applies against the mock provider, and checks that the
# token variable carries the sensitive mark (task 1), that one secret exists per service name
# (task 2), and that no token is stored in the secret version's ordinary secret_string
# attribute (task 3). A default on the variable (task 1) and the version argument next to the
# write-only argument (task 3) are not visible in a mock apply, so check.sh checks them
# statically on the .tf text.

mock_provider "aws" {}

variables {
  service_tokens = {
    billing = "grader-token-billing"
    search  = "grader-token-search"
  }
}

run "tokens_are_sensitive_and_not_stored" {
  command = apply

  assert {
    condition     = issensitive(var.service_tokens)
    error_message = "Task 1: var.service_tokens must be declared sensitive = true."
  }

  assert {
    condition     = length(aws_secretsmanager_secret.svc) == 2 && contains(keys(aws_secretsmanager_secret.svc), "billing") && contains(keys(aws_secretsmanager_secret.svc), "search")
    error_message = "Task 2: one aws_secretsmanager_secret.svc per service name (billing, search); iterate over the names with nonsensitive(toset(keys(...)))."
  }

  assert {
    condition     = alltrue([for k, v in aws_secretsmanager_secret_version.svc : nonsensitive(v.secret_string == null)])
    error_message = "Task 3: the token must not be passed in secret_string (stored in state); use secret_string_wo."
  }
}
