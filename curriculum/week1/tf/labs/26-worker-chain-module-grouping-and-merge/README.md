# Lab 26: worker chain module (grouping mode, `for_each` keys, `merge` order, rest-for-one dependents)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost.

**Objectives:** TFA-2 (dynamic configuration: `for` expressions with grouping mode and `if` filters, `merge`
precedence, `optional()` attributes) and TFA-4 (modules: call a local child module with `for_each`).

## Scenario

`var.workers` lists three workers in start order (`db`, `indexer`, `api`); each depends on the ones before it.
The root module calls `./modules/worker` once per worker and publishes three outputs. `starter/` plans until two
workers share a zone, and then it is wrong in four ways.

## Tasks

1. `output "by_zone"`: two workers in zone `a` cause a duplicate-key error. Use grouping mode so each zone maps
   to a list of names in start order.
2. `module "worker"`: replace `count` with `for_each` keyed by worker name, so `module.worker["api"]` exists and
   removing a worker does not renumber the others.
3. `tags`: `merge` gives precedence to later arguments. Make a worker's own tags override the defaults.
4. `output "dependents"`: under rest-for-one, a restart of a worker drags every worker after it in start order.
   The starter lists the ones before it.

`reference/` is the worked answer. Do not open it until you are done.

## Run

```bash
cd curriculum/week1/tf/labs/26-worker-chain-module-grouping-and-merge/starter   # or reference/
sh ../check.sh
```
Terraform 1.10 or newer.
