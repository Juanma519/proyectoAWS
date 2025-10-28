variable "region" {
  description = "AWS region"
  type        = string
}

variable "environment" {
  description = "Nombre del entorno (dev, prod, etc.)"
  type        = string
}

variable "default_tags" {
  description = "Etiquetas comunes a todos los recursos"
  type        = map(string)
  default = {
    ManagedBy = "Terraform"
  }
}
