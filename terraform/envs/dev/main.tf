terraform {
  required_version = ">= 1.7.0"
  backend "s3" {
    bucket = "your-terraform-state-bucket"
    key    = "immutable-infra/dev/terraform.tfstate"
    region = "us-east-1"
    # Enable state locking
    dynamodb_table = "terraform-state-lock"
    encrypt        = true
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project     = "immutable-infra-aws"
      Environment = "dev"
      ManagedBy   = "terraform"
      Repository  = "github.com/akhiladarsh/immutable-infra-aws"
    }
  }
}

# Pull the latest AMI ID built by the Packer pipeline
data "aws_ami" "hardened" {
  most_recent = true
  owners      = ["self"]

  filter {
    name   = "name"
    values = ["hardened-rhel9-*"]
  }

  filter {
    name   = "tag:CISLevel"
    values = ["1"]
  }
}

module "asg" {
  source = "../../modules/asg"

  name               = "app-dev"
  environment        = "dev"
  ami_id             = data.aws_ami.hardened.id
  instance_type      = "t3.medium"
  subnet_ids         = var.subnet_ids
  security_group_ids = [aws_security_group.app.id]
  min_size           = 1
  max_size           = 2
  desired_capacity   = 1
  log_group_base     = "/dev/app"

  tags = {
    CostCentre = "platform-dev"
  }
}

# Security group - no inbound SSH (use SSM Session Manager instead)
resource "aws_security_group" "app" {
  name        = "app-dev-sg"
  description = "App instances - no inbound SSH"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTPS outbound for SSM and CloudWatch"
  }

  tags = { Name = "app-dev-sg" }
}
