resource "random_id" "db_name_suffix" {
  byte_length = 4
}

locals {
  cloud_sql_instance_name = "demo-pg-${random_id.db_name_suffix.hex}" # Add random suffix to instance name to prevent instance reuse when rebuilding terraform project
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# ==================================================================
# Enable APIs
# ==================================================================

locals {
  required_apis = [
    "secretmanager.googleapis.com",
    "sqladmin.googleapis.com",
    "compute.googleapis.com",
    "servicenetworking.googleapis.com",
    "networkconnectivity.googleapis.com"
  ]
}

resource "google_project_service" "apis" {
  for_each = toset(local.required_apis)

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

# ==================================================================
# Add DB secret in Secret Manager
# ==================================================================

resource "google_secret_manager_regional_secret" "db-appuser-secret" {
  project   = var.project_id
  secret_id = "db-appuser-secret"
  location  = var.region

  deletion_protection = false
  depends_on          = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_regional_secret_version" "db-appuser-secret-version" {
  secret      = google_secret_manager_regional_secret.db-appuser-secret.id
  secret_data = var.db_appuser_password
}

resource "google_secret_manager_regional_secret" "db-ds-user-secret" {
  project   = var.project_id
  secret_id = "db-ds-user-secret"
  location  = var.region

  deletion_protection = false
  depends_on          = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_regional_secret_version" "db-ds-user-secret-version" {
  secret      = google_secret_manager_regional_secret.db-ds-user-secret.id
  secret_data = var.db_ds_user_password
}

# ==================================================================
# VPC & Connection Policy
# ==================================================================

resource "google_compute_network" "demo-vpc" {
  name                    = "demo-vpc"
  project                 = var.project_id
  auto_create_subnetworks = false
  depends_on              = [google_project_service.apis]
}

resource "google_compute_subnetwork" "demo-subnet" {
  name          = "demo-subnet"
  project       = var.project_id
  ip_cidr_range = "10.26.0.0/24"
  region        = var.region
  network       = google_compute_network.demo-vpc.id
}


resource "google_network_connectivity_service_connection_policy" "demo-policy" {
  # Connection policy for Cloud SQL PSC endpoint
  name          = "demo-policy"
  project       = var.project_id
  location      = var.region
  service_class = "google-cloud-sql"
  description   = "Connection Policy for CloudSQL PSC"
  network       = google_compute_network.demo-vpc.id
  psc_config {
    subnetworks = [google_compute_subnetwork.demo-subnet.id]
  }
}


# ==================================================================
# Cloud SQL
# ==================================================================

resource "google_sql_database_instance" "main" {
  project             = var.project_id
  name                = local.cloud_sql_instance_name
  database_version    = "POSTGRES_16"
  region              = var.region
  deletion_protection = false
  depends_on          = [google_network_connectivity_service_connection_policy.demo-policy]

  settings {
    tier              = var.db_tier
    availability_type = "ZONAL"
    edition           = "ENTERPRISE"
    data_api_access   = "ALLOW_DATA_API"

    database_flags {
      # WAL log
      name  = "cloudsql.logical_decoding"
      value = "on"
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
    }

    ip_configuration {

      # Private Service connect
      psc_config {
        psc_enabled               = true
        allowed_consumer_projects = [var.project_id]

        psc_auto_connections {
          consumer_network            = google_compute_network.demo-vpc.id
          consumer_service_project_id = var.project_id
        }
      }
      ipv4_enabled = false
      ssl_mode     = "ENCRYPTED_ONLY"
    }
  }
}

# ==================================================================
# Create DB users
# ==================================================================

resource "google_sql_database" "app_db" {
  project  = var.project_id
  name     = "appdb"
  instance = google_sql_database_instance.main.name
}

resource "google_sql_user" "superuser" {
  project         = var.project_id
  instance        = google_sql_database_instance.main.name
  name            = "appuser"
  password        = var.db_appuser_password
  deletion_policy = "ABANDON"
}

resource "google_sql_user" "datastream_user" {
  project         = var.project_id
  instance        = google_sql_database_instance.main.name
  name            = "datastream"
  password        = var.db_ds_user_password
  deletion_policy = "ABANDON"
}

