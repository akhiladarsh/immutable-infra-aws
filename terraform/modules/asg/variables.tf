variable "name" {
  type        = string
  description = "Base name for all resources"
}

variable "environment" {
  type        = string
  description = "dev or prod"
}

variable "ami_id" {
  type        = string
  description = "AMI ID output from the Packer build pipeline"
}

variable "instance_type" {
  type    = string
  default = "t3.medium"
}

variable "subnet_ids" {
  type        = list(string)
  description = "Private subnet IDs for the ASG"
}

variable "security_group_ids" {
  type        = list(string)
  description = "Security groups to attach to each instance"
}

variable "target_group_arns" {
  type        = list(string)
  default     = []
  description = "ALB target group ARNs"
}

variable "min_size" {
  type    = number
  default = 1
}

variable "max_size" {
  type    = number
  default = 4
}

variable "desired_capacity" {
  type    = number
  default = 2
}

variable "root_volume_size" {
  type    = number
  default = 20
}

variable "log_group_base" {
  type        = string
  description = "CloudWatch log group prefix"
}

variable "tags" {
  type    = map(string)
  default = {}
}
