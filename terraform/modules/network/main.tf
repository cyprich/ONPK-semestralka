# Siet: VPC + jeden verejny subnet + Internet Gateway
# oficialny modul https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "${var.name}-vpc"
  cidr = var.vpc_cidr

  azs            = [var.availability_zone]
  public_subnets = [var.public_subnet_cidr]

  # verejny subnet ma route do Internet Gateway, NAT netreba (a je spoplatneny)
  create_igw              = true
  enable_nat_gateway      = false
  map_public_ip_on_launch = true
}
