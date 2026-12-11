locals {
  default_tags = { Owner = "platform", Strategy = "rest_for_one" }
  # Start position of each worker: its index in the list.
  position = { for i, w in var.workers : w.name => i }
}

module "worker" {
  source   = "./modules/worker"
  for_each = { for w in var.workers : w.name => w }

  name     = each.key
  position = local.position[each.key]
  # Later arguments win: a worker's own tags override the defaults.
  tags = merge(local.default_tags, each.value.tags)
}

output "by_zone" {
  description = "Worker names per zone, in start order (grouping mode)."
  value       = { for w in var.workers : w.zone => w.name... }
}

output "tags" {
  value = { for k, m in module.worker : k => m.tags }
}

output "dependents" {
  description = "Who a restart of each worker drags with it under rest_for_one: every worker after it in start order."
  value = {
    for w in var.workers : w.name => [
      for x in var.workers : x.name if local.position[x.name] > local.position[w.name]
    ]
  }
}
