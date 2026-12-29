variable "cluster_name" {
  type    = string
  default = "insights"
}

variable "gitops_repo_url" {
  type        = string
  description = "HTTPS URL of the GitOps repository"
}

variable "grafana_password" {
  type      = string
  sensitive = true
}

variable "mlflow_data_dir" {
  type        = string
  description = "Folder on this machine that keeps the MLflow data"
  default     = "~/.local/share/network-insights/mlflow"
}
