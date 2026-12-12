# Hedronite lab 22 starter: a worker pool that reads the wrong network workspace, pins pasted
# subnet IDs, fights an autoscaler over desired_capacity, and has a queue nobody imported.
# Valid HCL, wrong behaviour on purpose. See ../README.md for the tasks.

# The network stack keeps one state per workspace (dev, prod) in the same S3 backend. The backend
# settings are placeholders: the grader never reads a real state file.
data "terraform_remote_state" "network" {
  backend = "s3"
  # TODO(task 1a): this stack runs in production, but it reads the dev workspace's outputs.
  #                Point the data source at the prod workspace.
  workspace = "dev"
  config = {
    bucket = "hx-lab22-network-state"
    key    = "network/terraform.tfstate"
    region = "us-east-1"
  }
}

# TODO(task 3): this queue already exists in AWS (created by hand last year). The next apply
#               would try to create it again. Adopt it with an import block whose id is the
#               queue URL below, so the apply imports instead of creating.
#               Queue URL: https://sqs.us-east-1.amazonaws.com/123456789012/hx-lab22-jobs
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

  # TODO(task 1b): these subnet IDs were pasted from the network stack last quarter. Read them
  #                from the remote state output private_subnet_ids so a network change follows.
  vpc_zone_identifier = ["subnet-pasted-last-quarter"]

  launch_template {
    id      = aws_launch_template.worker.id
    version = "$Latest"
  }

  # TODO(task 2): a scaling policy outside this configuration changes desired_capacity all day,
  #               and every plan proposes to reset it to 2. Stop Terraform from proposing that
  #               change with a lifecycle ignore_changes, while still managing every other argument.
}

output "workers_group" {
  value = aws_autoscaling_group.workers.name
}
