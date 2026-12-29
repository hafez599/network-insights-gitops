locals {
  mlflow_data_dir = pathexpand(var.mlflow_data_dir)
}

# Create the folder as the current user. Docker would create it as root,
# and MLflow (UID 1000) could not write to it.
resource "terraform_data" "mlflow_data_dir" {
  input = local.mlflow_data_dir

  provisioner "local-exec" {
    command     = "mkdir -p \"$DATA_DIR\""
    environment = { DATA_DIR = local.mlflow_data_dir }
  }
}

resource "kind_cluster" "this" {
  depends_on = [terraform_data.mlflow_data_dir]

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

      # MLflow models and database, kept when the cluster is destroyed
      extra_mounts {
        host_path      = local.mlflow_data_dir
        container_path = "/data/mlflow"
      }
    }
  }
}