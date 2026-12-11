aws_region          = "ap-southeast-2"
project_name        = "aws-free-tier-platform"
environment         = "prod"
vpc_cidr            = "10.1.0.0/16"
public_subnet_cidrs = ["10.1.1.0/24", "10.1.2.0/24"]
instance_type       = "t2.micro"
budget_limit_usd    = "10"
