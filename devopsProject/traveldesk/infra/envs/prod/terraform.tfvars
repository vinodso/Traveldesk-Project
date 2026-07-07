project_name = "traveldesk"
environment  = "prod"
aws_region   = "ap-south-1"

vpc_cidr             = "10.1.0.0/16"
public_subnet_cidrs  = ["10.1.1.0/24", "10.1.2.0/24"]
private_subnet_cidrs = ["10.1.10.0/24", "10.1.11.0/24"]
availability_zones   = ["ap-south-1a", "ap-south-1b"]

container_image = "nginx:latest"
container_port  = 80
task_cpu        = 512
task_memory     = 1024
desired_count   = 2

db_name                 = "traveldesk"
db_username             = "traveldesk_admin"
db_password             = "Prod$ecure5678!"
db_instance_class       = "db.t3.medium"
allocated_storage       = 100
backup_retention_period = 30
deletion_protection     = true
multi_az                = true
