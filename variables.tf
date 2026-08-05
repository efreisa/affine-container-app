variable "project_name" {
  description = "Project name used in resource naming"
  type        = string
  default     = "affine"
}

variable "environment" {
  description = "Deployment environment (dev, test, prod, etc.)"
  type        = string
  default     = "prod"
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "francecentral"
}

variable "affine_image" {
  description = "AFFiNE container image"
  type        = string
  default     = "ghcr.io/toeverything/affine:stable"
}

variable "affine_server_host" {
  description = "Public host name for AFFiNE (FQDN without protocol)"
  type        = string
}

variable "affine_external_url" {
  description = "Public URL for AFFiNE (for example: https://affine.example.com)"
  type        = string
}

variable "affine_server_https" {
  description = "Set true when AFFiNE is exposed through HTTPS"
  type        = bool
  default     = true
}

variable "affine_indexer_enabled" {
  description = "Enable AFFiNE indexer"
  type        = bool
  default     = false
}

variable "affine_cpu" {
  description = "CPU allocated to the AFFiNE container"
  type        = number
  default     = 1
}

variable "affine_memory" {
  description = "Memory allocated to the AFFiNE container"
  type        = string
  default     = "2Gi"
}

variable "min_replicas" {
  description = "Minimum number of AFFiNE app replicas"
  type        = number
  default     = 1
}

variable "max_replicas" {
  description = "Maximum number of AFFiNE app replicas"
  type        = number
  default     = 2
}

variable "postgres_admin_username" {
  description = "Admin username for PostgreSQL Flexible Server"
  type        = string
  default     = "affineadmin"
}

variable "postgres_database_name" {
  description = "Database name used by AFFiNE"
  type        = string
  default     = "affine"
}

variable "postgres_version" {
  description = "PostgreSQL version"
  type        = string
  default     = "16"
}

variable "postgres_sku_name" {
  description = "SKU for PostgreSQL Flexible Server"
  type        = string
  default     = "B_Standard_B1ms"
}

variable "postgres_storage_mb" {
  description = "Storage size for PostgreSQL Flexible Server in MB"
  type        = number
  default     = 32768
}

variable "postgres_zone" {
  description = "Availability zone for PostgreSQL Flexible Server"
  type        = string
  default     = "1"
}

variable "storage_suffix" {
  description = "Short suffix to keep Storage Account names globally unique (3-6 lowercase alphanumeric chars)"
  type        = string
  default     = "001"
}
