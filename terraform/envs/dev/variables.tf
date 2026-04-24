variable "region" {
  type    = string
  default = "us-east-1"
}

variable "vpc_id" {
  type        = string
  description = "VPC ID - set in terraform.tfvars or via TF_VAR_vpc_id"
}

variable "subnet_ids" {
  type        = list(string)
  description = "Private subnet IDs"
}
