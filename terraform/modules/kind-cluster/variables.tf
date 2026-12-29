variable "name" {
  type = string
}

variable "http_port" {
  type    = number
  default = 8080
}

variable "mlflow_port" {
  type    = number
  default = 5000
}

variable "grafana_port" {
  type    = number
  default = 3000
}

variable "prometheus_port" {
  type    = number
  default = 9090
}

variable "mlflow_data_dir" {
  type = string
}
