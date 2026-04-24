output "asg_name" {
  value       = aws_autoscaling_group.this.name
  description = "Name of the Auto Scaling Group"
}

output "asg_arn" {
  value       = aws_autoscaling_group.this.arn
  description = "ARN of the Auto Scaling Group"
}

output "launch_template_id" {
  value       = aws_launch_template.this.id
  description = "Launch Template ID"
}

output "launch_template_latest_version" {
  value       = aws_launch_template.this.latest_version
  description = "Latest Launch Template version"
}

output "instance_role_arn" {
  value       = aws_iam_role.this.arn
  description = "IAM role ARN attached to instances"
}
