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