variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "region" {
  type        = string
  default     = "asia-east1"
  description = "GCP Region for Cloud SQL"
}

variable "db_tier" {
  type        = string
  default     = "db-f1-micro"
  description = "Cloud SQL machine tier"
}

variable "db_appuser_password" {
  type        = string
  sensitive   = true
  description = "Cloud SQL superuser password"
}

variable "db_ds_user_password" {
  type        = string
  sensitive   = true
  description = "Cloud SQL datastream user password"
}