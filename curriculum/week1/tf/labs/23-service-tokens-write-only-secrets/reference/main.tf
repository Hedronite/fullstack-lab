# Hedronite lab 23 reference: the worked answer. Do not open it until you are done.

resource "aws_secretsmanager_secret" "svc" {
  # Keys of a sensitive map are sensitive too. The service names are not secret, so this one
  # derived value is deliberately un-marked; the tokens stay sensitive.
  for_each = nonsensitive(toset(keys(var.service_tokens)))

  name = "hx-lab23/${each.key}"
}

resource "aws_secretsmanager_secret_version" "svc" {
  for_each = nonsensitive(toset(keys(var.service_tokens)))

  secret_id = aws_secretsmanager_secret.svc[each.key].id

  # Write-only: sent to the provider, never stored in state or plan files. Terraform cannot see
  # a changed value, so rotate a token by raising secret_string_wo_version.
  secret_string_wo         = var.service_tokens[each.key]
  secret_string_wo_version = 1
}

output "secret_arns" {
  description = "ARN of each service's secret (not secret itself)."
  value       = { for k, s in aws_secretsmanager_secret.svc : k => s.arn }
}
