output "public_ip" {
  value = aws_instance.this.public_ip
}

output "app_url" {
  value = "http://${aws_instance.this.public_ip}:${var.node_port}"
}
