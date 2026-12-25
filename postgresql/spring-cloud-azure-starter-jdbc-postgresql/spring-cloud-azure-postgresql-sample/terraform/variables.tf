variable "application_name" {
  type        = string
  description = "The name of your PostgreSQL flexible server."
  default     = "postgresql-sample"
}

variable "location" {
  type        = string
  description = "The Azure region for the PostgreSQL server and, by default, the resource group."
  default     = "eastus"
}

variable "resource_group_location" {
  type        = string
  description = "Override for the resource group region, useful when reusing an existing group."
  default     = null
}

variable "client_public_ipv4" {
  type        = string
  description = "Public IPv4 address used by the PostgreSQL client for outbound TCP port 5432. When omitted, Terraform detects its own HTTPS egress address."
  default     = null
}

variable "administrator_login" {
  type        = string
  description = "The administrator name of the PostgreSQL server."
  default     = "azure"
}

variable "database_name" {
  type        = string
  description = "The database name of the PostgreSQL server."
  default     = "demo"
}

variable "aad_administrator_name" {
  type        = string
  description = "The Microsoft Entra ID administrator name."
  default     = "spring"
}

variable "sample_tag_value" {
  type        = string
  description = "The value of spring-cloud-azure-sample tag."
  default     = "true"
}
