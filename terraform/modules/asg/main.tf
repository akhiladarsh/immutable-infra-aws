# Terraform module: Auto Scaling Group with Launch Template
# Uses the AMI ID output from the Packer build.
# Instances are immutable - never SSH'd into, never modified post-launch.
# Changes are made by building a new AMI and updating the Launch Template.

terraform {
  required_version = ">= 1.7.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# -------------------------------------------------------------------------
# Launch Template
# -------------------------------------------------------------------------
resource "aws_launch_template" "this" {
  name_prefix   = "${var.name}-"
  image_id      = var.ami_id
  instance_type = var.instance_type

  # IMDSv2 required
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # IAM instance profile (SSM + CloudWatch)
  iam_instance_profile {
    name = aws_iam_instance_profile.this.name
  }

  network_interfaces {
    associate_public_ip_address = false
    security_groups             = var.security_group_ids
    delete_on_termination       = true
  }

  # Encrypted root volume
  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = var.root_volume_size
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  # User data: configure CloudWatch agent with the baked-in config
  user_data = base64encode(templatefile("${path.module}/userdata.sh.tpl", {
    environment    = var.environment
    log_group_base = var.log_group_base
  }))

  tag_specifications {
    resource_type = "instance"
    tags = merge(var.tags, {
      Name        = var.name
      Environment = var.environment
      AMI         = var.ami_id
      ManagedBy   = "terraform"
    })
  }

  lifecycle {
    create_before_destroy = true
  }
}

# -------------------------------------------------------------------------
# Auto Scaling Group
# -------------------------------------------------------------------------
resource "aws_autoscaling_group" "this" {
  name                = "${var.name}-${var.environment}"
  vpc_zone_identifier = var.subnet_ids
  target_group_arns   = var.target_group_arns
  min_size            = var.min_size
  max_size            = var.max_size
  desired_capacity    = var.desired_capacity

  health_check_type         = "ELB"
  health_check_grace_period = 120

  launch_template {
    id      = aws_launch_template.this.id
    version = "$Latest"
  }

  # Rolling instance refresh when Launch Template changes
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 90
      instance_warmup        = 60
    }
  }

  dynamic "tag" {
    for_each = merge(var.tags, {
      Name        = var.name
      Environment = var.environment
      ManagedBy   = "terraform"
    })
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [desired_capacity]
  }
}

# -------------------------------------------------------------------------
# IAM: instance profile for SSM + CloudWatch
# -------------------------------------------------------------------------
resource "aws_iam_role" "this" {
  name = "${var.name}-instance-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "cloudwatch" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_instance_profile" "this" {
  name = "${var.name}-instance-profile"
  role = aws_iam_role.this.name
}
