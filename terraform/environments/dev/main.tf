# Prostredie: dev
# Ma vlastny Terraform state (v tomto adresari), nezavisly od ostatnych prostredi.

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region     = var.aws_region
  access_key = var.aws_access_key
  secret_key = var.aws_secret_key

  # vsetky zdroje dostanu tag s nazvom prostredia
  default_tags {
    tags = {
      Project     = "onpk"
      Environment = "dev"
    }
  }
}

# verejna IP pracovnej stanice (pre Security Group)
data "http" "my_ip" {
  url = "https://checkip.amazonaws.com"
}

module "network" {
  source = "../../modules/network"

  name               = "onpk-dev"
  vpc_cidr           = "10.0.0.0/16"
  public_subnet_cidr = "10.0.1.0/24"
  availability_zone  = "${var.aws_region}a"
}

module "minikube" {
  source = "../../modules/minikube"

  name         = "onpk-dev"
  vpc_id       = module.network.vpc_id
  subnet_id    = module.network.public_subnet_id
  allowed_cidr = "${chomp(data.http.my_ip.response_body)}/32"

  # mensia instancia (4 GB RAM) staci na vyvoj
  instance_type = "c7i-flex.large"
  app_version   = var.app_version
}
