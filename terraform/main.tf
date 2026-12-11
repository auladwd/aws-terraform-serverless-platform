data "aws_caller_identity" "current" {}

resource "random_id" "suffix" {
  byte_length = 4
}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

module "vpc" {
  source = "./modules/vpc"

  name_prefix         = local.name_prefix
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidrs = var.public_subnet_cidrs
  ssh_allowed_cidr    = var.ssh_allowed_cidr
}

module "s3_artifacts" {
  source = "./modules/s3_artifacts"

  name_prefix = local.name_prefix
  bucket_name = "${local.name_prefix}-artifacts-${random_id.suffix.hex}"
  environment = var.environment
  aws_region  = var.aws_region
  account_id  = data.aws_caller_identity.current.account_id
}

module "serverless_api" {
  source = "./modules/serverless_api"

  name_prefix    = local.name_prefix
  project_name   = var.project_name
  environment    = var.environment
  lambda_src_dir = "${path.module}/../app/lambda"
}

module "ec2_web" {
  source = "./modules/ec2_web"

  name_prefix          = local.name_prefix
  environment          = var.environment
  aws_region           = var.aws_region
  subnet_id            = module.vpc.public_subnet_ids[0]
  security_group_id    = module.vpc.web_security_group_id
  instance_type        = var.instance_type
  ssh_key_name         = var.ssh_key_name
  s3_bucket_arn        = module.s3_artifacts.bucket_arn
  s3_bucket_name       = module.s3_artifacts.bucket_name
  api_gateway_endpoint = module.serverless_api.api_endpoint
}

module "billing_guardrail" {
  count  = var.billing_alert_email != "" ? 1 : 0
  source = "./modules/billing_guardrail"

  name_prefix      = local.name_prefix
  budget_limit_usd = var.budget_limit_usd
  alert_email      = var.billing_alert_email
}
