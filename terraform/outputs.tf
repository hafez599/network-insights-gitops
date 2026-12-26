output "kube_context" {
  value = "kind-${var.cluster_name}"
}

output "app_url" {
  value = "http://localhost:8080"
}