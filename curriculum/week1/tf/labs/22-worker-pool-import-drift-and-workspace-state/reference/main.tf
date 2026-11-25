# Hedronite lab 22 reference: prod workspace outputs, subnets from remote state, drift on
# desired_capacity ignored, existing queue adopted with an import block.

data "terraform_remote_state" "network" {
  backend   = "s3"
  workspace = "prod"
  config = {
    bucket = "hx-lab22-network-state"
    key    = "network/terraform.tfstate"
    region = "us-east-1"
  }
}

import {
  to = aws_sqs_queue.jobs
  id = "https://sqs.us-east-1.amazonaws.com/123456789012/hx-lab22-jobs"
}

resource "aws_sqs_queue" "jobs" {
  name = "hx-lab22-jobs"
}

resource "aws_launch_template" "worker" {
  name_prefix   = "hx-lab22-worker-"
  image_id      = "ami-0123456789abcdef0"
  instance_type = "t3.micro"
}

resource "aws_autoscaling_group" "workers" {
  name             = "hx-lab22-workers"
  min_size         = 1
  max_size         = 6
  desired_capacity = 2

  vpc_zone_identifier = data.terraform_remote_state.network.outputs.private_subnet_ids

  launch_template {
    id      = aws_launch_template.worker.id
    version = "$Latest"
  }

  lifecycle {
    ignore_changes = [desired_capacity]
  }
}

output "workers_group" {
  value = aws_autoscaling_group.workers.name
}
