module "cluster" {
  source          = "./modules/kind-cluster"
  name            = var.cluster_name
  mlflow_data_dir = var.mlflow_data_dir
}

resource "kubernetes_namespace_v1" "this" {
  for_each = toset(["insights", "monitoring"])

  metadata {
    name = each.key
  }
}

resource "kubernetes_secret_v1" "grafana_admin" {
  metadata {
    name      = "grafana-admin"
    namespace = kubernetes_namespace_v1.this["monitoring"].metadata[0].name
  }

  data = {
    "admin-user"     = "admin"
    "admin-password" = var.grafana_password
  }
}

module "argocd" {
  source          = "./modules/argocd"
  gitops_repo_url = var.gitops_repo_url
}