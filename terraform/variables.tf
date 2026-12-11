variable "aws_region" {
  description = "AWS region to deploy Free Tier resources into (e.g. ap-southeast-2 or us-east-1)."
  type        = string
  default     = "ap-southeast-2"
}

variable "project_name" {
  description = "Base name prefix for all provisioned AWS resources."
  type        = string
  default     = "aws-free-tier-platform"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "project_name must contain only lowercase letters, numbers, and hyphens."
  }
}

variable "environment" {
  description = "Deployment environment (dev or prod)."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be either 'dev' or 'prod'."
  }
}

variable "vpc_cidr" {
  description = "CIDR block for the custom VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for the two public subnets across two Availability Zones."
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "instance_type" {
  description = "EC2 instance type. Keep t2.micro or t3.micro for AWS Free Tier eligibility."
  type        = string
  default     = "t2.micro"

  validation {
    condition     = contains(["t2.micro", "t3.micro"], var.instance_type)
    error_message = "Only Free Tier eligible instance types (t2.micro or t3.micro) are permitted."
  }
}

variable "ssh_key_name" {
  description = "Optional EC2 key pair name for SSH access. Leave empty to use AWS SSM Session Manager (recommended)."
  type        = string
  default     = ""
}

variable "ssh_allowed_cidr" {
  description = "Optional single IP CIDR (e.g. 203.0.113.10/32) allowed for SSH port 22. Leave empty to keep port 22 closed."
  type        = string
  default     = ""
}

variable "budget_limit_usd" {
  description = "Monthly AWS Budget alert threshold in USD when billing_alert_email is set."
  type        = string
  default     = "5"
}

variable "billing_alert_email" {
  description = "Optional email address for AWS Budgets Free Tier spending alerts. Leave empty to skip creating the budget."
  type        = string
  default     = ""
}
