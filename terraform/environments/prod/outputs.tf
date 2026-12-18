output "public_ip" {
  value = module.minikube.public_ip
}

output "app_url" {
  description = "aplikacia je dostupna cca 5 minut po apply"
  value       = module.minikube.app_url
}

output "ssh" {
  value = "ssh ubuntu@${module.minikube.public_ip}"
}

output "setup_log" {
  description = "priebeh instalacie na instancii"
  value       = "ssh ubuntu@${module.minikube.public_ip} tail -f /var/log/cloud-init-output.log"
}
