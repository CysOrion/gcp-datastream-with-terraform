variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "region" {
  type        = string
  default     = "asia-east1"
  description = "GCP Region for Cloud SQL"
}

variable "cloudsql_ip" {
  type        = string
  description = "Cloud SQL ipv4 address in configured Private Service Connect Endpoint"
}

variable "ds_user_secret_name" {
  type        = string
  sensitive   = true
  description = "Secret manager resource name for datastream user credential"
}