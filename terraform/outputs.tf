output "vpc_id" {
  description = "ID of the custom VPC."
  value       = module.vpc.vpc_id
}

output "ec2_instance_id" {
  description = "EC2 instance ID (use with AWS SSM Session Manager)."
  value       = module.ec2_web.instance_id
}

output "ec2_public_ip" {
  description = "Public IPv4 address of the EC2 web server."
  value       = module.ec2_web.public_ip
}

output "web_dashboard_url" {
  description = "HTTP URL for the Nginx dashboard on EC2."
  value       = "http://${module.ec2_web.public_ip}"
}

output "web_health_url" {
  description = "HTTP URL for the EC2 Nginx health endpoint."
  value       = "http://${module.ec2_web.public_ip}/health"
}

output "api_gateway_url" {
  description = "Base invoke URL for the Serverless HTTP API."
  value       = module.serverless_api.api_endpoint
}

output "dynamodb_table_name" {
  description = "Name of the Always Free DynamoDB events table."
  value       = module.serverless_api.dynamodb_table_name
}

output "s3_bucket_name" {
  description = "Name of the encrypted S3 artifacts bucket."
  value       = module.s3_artifacts.bucket_name
}

output "ssm_connect_command" {
  description = "AWS CLI command to open a keyless shell via Systems Manager Session Manager."
  value       = "aws ssm start-session --target ${module.ec2_web.instance_id} --region ${var.aws_region}"
}
