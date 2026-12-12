locals {
  default_tags = { Owner = "platform", Strategy = "rest_for_one" }
  # Start position of each worker: its index in the list.
  position = { for i, w in var.workers : w.name => i }
}

module "worker" {
  source = "./modules/worker"
  # TODO (Task 2): numbered instances renumber when a worker is removed; key them by name.
  count = length(var.workers)

  name     = var.workers[count.index].name
  position = count.index
  # TODO (Task 3): a worker's own tags must override the defaults.
  tags = merge(var.workers[count.index].tags, local.default_tags)
}

output "by_zone" {
  description = "Worker names per zone, in start order."
  # TODO (Task 1): two workers in one zone make this a duplicate-key error.
  value = { for w in var.workers : w.zone => w.name }
}

output "tags" {
  value = { for i, m in module.worker : var.workers[i].name => m.tags }
}

output "dependents" {
  description = "Who a restart of each worker drags with it under rest_for_one."
  # TODO (Task 4): this lists the workers BEFORE each one; rest_for_one drags the ones after it.
  value = {
    for w in var.workers : w.name => [
      for x in var.workers : x.name if local.position[x.name] < local.position[w.name]
    ]
  }
}
