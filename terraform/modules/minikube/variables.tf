variable "name" {
  description = "prefix nazvov, napr. onpk-dev"
  type        = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  description = "verejny subnet, do ktoreho sa instancia vytvori"
  type        = string
}

variable "allowed_cidr" {
  description = "jedina adresa, z ktorej je povolene SSH a aplikacia, napr. 1.2.3.4/32"
  type        = string
}

variable "instance_type" {
  # minikube potrebuje aspon 2 vCPU a 4 GB RAM
  description = "typ EC2 instancie"
  type        = string
}

variable "ssh_public_key_path" {
  description = "verejny SSH kluc pre pristup na instanciu"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "repo_url" {
  description = "git repozitar s Helm chartmi"
  type        = string
  default     = "https://github.com/cyprich/ONPK-semestralka.git"
}

variable "app_version" {
  description = "verzia images na Docker Hube (tag)"
  type        = string
}

variable "node_port" {
  description = "NodePort frontendu (30000-32767), otvoreny aj v Security Group"
  type        = number
  default     = 30080
}
