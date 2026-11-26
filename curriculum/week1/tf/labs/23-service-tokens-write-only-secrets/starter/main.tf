# Hedronite lab 23 starter: one Secrets Manager secret per internal service.
# Valid HCL, wrong behaviour on purpose. See ../README.md for the tasks.

# TODO(task 2): once var.service_tokens is sensitive, Terraform refuses it as a for_each
#               argument ("Sensitive values ... cannot be used as for_each arguments"). The
#               service names are not secret; only the tokens are. Iterate over the names alone
#               and mark that one derived value with nonsensitive().
resource "aws_secretsmanager_secret" "svc" {
  for_each = var.service_tokens

  name = "hx-lab23/${each.key}"
}

# TODO(task 3): secret_string is stored in state in plain text. Use the write-only argument
#               secret_string_wo with secret_string_wo_version = 1, and look the token up by
#               key (var.service_tokens[each.key]).
resource "aws_secretsmanager_secret_version" "svc" {
  for_each = var.service_tokens

  secret_id     = aws_secretsmanager_secret.svc[each.key].id
  secret_string = each.value
}

output "secret_arns" {
  description = "ARN of each service's secret (not secret itself)."
  value       = { for k, s in aws_secretsmanager_secret.svc : k => s.arn }
}
