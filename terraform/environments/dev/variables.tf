# AWS prihlasovacie udaje (zadavaju sa v terraform.tfvars, nie su v gite)
variable "aws_access_key" {
  type      = string
  sensitive = true
}

variable "aws_secret_key" {
  type      = string
  sensitive = true
}

variable "aws_region" {
  type    = string
  default = "eu-central-1"
}

variable "app_version" {
  description = "verzia images na Docker Hube (tag)"
  type        = string
  default     = "1.0.1"
}
