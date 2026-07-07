# Remote state is stored in S3.
# For local plan-only validation, run:
#   terraform init -backend=false
#   terraform plan -refresh=false -var-file="terraform.tfvars"

terraform {
  backend "s3" {
    bucket         = "traveldesk-tfstate-prod"
    key            = "prod/terraform.tfstate"
    region         = "ap-south-1"
    encrypt        = true
    dynamodb_table = "traveldesk-tfstate-lock-prod"
  }
}
