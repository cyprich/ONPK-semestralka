variable "name" {
  description = "prefix nazvov, napr. onpk-dev"
  type        = string
}

variable "vpc_cidr" {
  description = "rozsah IP adries VPC"
  type        = string
}

variable "public_subnet_cidr" {
  description = "rozsah IP adries verejneho subnetu (cast vpc_cidr)"
  type        = string
}

variable "availability_zone" {
  type = string
}
