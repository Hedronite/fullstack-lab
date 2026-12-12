# Hedronite lab 22 (worker pool: import, drift and workspace state) grader.
# Offline by construction: mock_provider means no cloud credentials, no cloud calls, no cost.
# Needs Terraform >= 1.7 for mock_provider and override_data; the lab pins 1.10.5 (the lab image).
#
# The run applies the configuration against the mock provider and checks that the worker subnets
# come from the network remote state (task 1b) and that the remote state read targets the prod
# workspace (task 1a). The remote state read is replaced by override_data, so no backend is
# contacted. The ignore_changes rule (task 2) and the import block (task 3) are not observable in
# a mock apply on empty state, so check.sh checks them statically on the .tf text.

mock_provider "aws" {}

override_data {
  target = data.terraform_remote_state.network
  values = {
    outputs = {
      private_subnet_ids = ["subnet-0aaa1111bbbb2222c", "subnet-0ddd3333eeee4444f"]
    }
  }
}

# The mock provider generates random strings for computed attributes. The launch template id must
# look like a real one for the Auto Scaling group's validation, and the queue is an import target:
# Terraform refuses to import into a mock provider unless the resource is overridden.
override_resource {
  target = aws_launch_template.worker
  values = {
    id = "lt-0123456789abcdef0"
  }
}

override_resource {
  target = aws_sqs_queue.jobs
  values = {
    id  = "https://sqs.us-east-1.amazonaws.com/123456789012/hx-lab22-jobs"
    arn = "arn:aws:sqs:us-east-1:123456789012:hx-lab22-jobs"
  }
}

run "workers_use_prod_network_subnets" {
  command = apply

  assert {
    condition     = data.terraform_remote_state.network.workspace == "prod"
    error_message = "Task 1a: the terraform_remote_state data source must read the prod workspace."
  }

  assert {
    condition     = aws_autoscaling_group.workers.vpc_zone_identifier == toset(["subnet-0aaa1111bbbb2222c", "subnet-0ddd3333eeee4444f"])
    error_message = "Task 1b: vpc_zone_identifier must come from the network remote state output private_subnet_ids, not pasted IDs."
  }
}
