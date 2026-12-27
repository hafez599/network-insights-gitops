resource "kind_cluster" "this" {
  name           = var.name
  wait_for_ready = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"

      # Nginx NodePort
      extra_port_mappings {
        container_port = 30080
        host_port      = var.http_port
        listen_address = "127.0.0.1"
      }

      # MLflow NodePort, used for training from the laptop
      extra_port_mappings {
        container_port = 30500
        host_port      = var.mlflow_port
        listen_address = "127.0.0.1"
      }

      extra_port_mappings {
        container_port = 30030
        host_port      = var.grafana_port
        listen_address = "127.0.0.1"
      }

      extra_port_mappings {
        container_port = 30090
        host_port      = var.prometheus_port
        listen_address = "127.0.0.1"
      }
    }
  }
}