project_name = "traveldesk"
environment  = "dev"
aws_region   = "ap-south-1"

vpc_cidr             = "10.0.0.0/16"
public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
private_subnet_cidrs = ["10.0.10.0/24", "10.0.11.0/24"]
availability_zones   = ["ap-south-1a", "ap-south-1b"]

container_image = "nginx:latest"
container_port  = 80
task_cpu        = 256
task_memory     = 512
desired_count   = 1

db_name                 = "traveldesk"
db_username             = "traveldesk_admin"
db_password             = "Dev$ecure1234!"
db_instance_class       = "db.t3.micro"
allocated_storage       = 20
backup_retention_period = 7
deletion_protection     = false
multi_az                = false
