# EC2 instancia s minikube a nasadenou aplikaciou TaskList

terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
    random = {
      source = "hashicorp/random"
    }
  }
}

# --- Security Group: iba SSH a port aplikacie, iba z povolenej IP -----------

resource "aws_security_group" "this" {
  name        = "${var.name}-sg"
  description = "SSH a aplikacia TaskList iba z IP pracovnej stanice"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  ingress {
    description = "TaskList frontend (NodePort)"
    from_port   = var.node_port
    to_port     = var.node_port
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  # odchadzajuca komunikacia (apt, Docker Hub, GitHub) je povolena
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# --- SSH kluc ----------------------------------------------------------------

resource "aws_key_pair" "this" {
  key_name   = "${var.name}-key"
  public_key = file(pathexpand(var.ssh_public_key_path))
}

# --- heslo do MongoDB (ulozi sa iba v Terraform state) ----------------------

resource "random_password" "mongodb" {
  length  = 24
  special = false # heslo ide do URL a do helm --set
}

# --- EC2 instancia -----------------------------------------------------------

# najnovsi Ubuntu 24.04 LTS od Canonicalu
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_instance" "this" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.this.id]
  key_name               = aws_key_pair.this.key_name

  # images (minikube, mongo, aplikacia) potrebuju viac ako predvolenych 8 GB
  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  # skript pri prvom starte: nastroje + minikube + nasadenie aplikacie
  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    repo_url         = var.repo_url
    app_version      = var.app_version
    node_port        = var.node_port
    mongodb_password = random_password.mongodb.result
  })
  # pri zmene skriptu sa instancia vytvori nanovo
  user_data_replace_on_change = true

  tags = {
    Name = "${var.name}-minikube"
  }
}
