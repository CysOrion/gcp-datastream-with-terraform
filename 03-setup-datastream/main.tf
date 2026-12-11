provider "google" {
  project = var.project_id
  region  = var.region
}

data "google_project" "current" {
  project_id = var.project_id
}

# ==================================================================
# Local variables
# ==================================================================

locals {
  required_apis = [
    "datastream.googleapis.com",
    "bigquery.googleapis.com"
  ]

  datastream_roles = [
    "roles/datastream.serviceAgent",
    "roles/bigquery.dataEditor",
    "roles/bigquery.jobUser",
  ]
}

# ==================================================================
# Enable apis
# ==================================================================

resource "google_project_service" "apis" {
  for_each = toset(local.required_apis)

  service            = each.value
  disable_on_destroy = false
}

resource "google_project_service_identity" "datastream" {
  provider = google-beta

  project = var.project_id
  service = google_project_service.apis["datastream.googleapis.com"].service
}

# ==================================================================
# Grant Datastream service agent permissions
# ==================================================================

resource "google_project_iam_member" "datastream-sa" {
  for_each = toset(local.datastream_roles)

  project    = var.project_id
  role       = each.value
  member     = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-datastream.iam.gserviceaccount.com"
  depends_on = [google_project_service_identity.datastream]
}

# ==================================================================
# Create Network Attachment
# ==================================================================

data "google_compute_subnetwork" "demo-subnet" {
  name    = "demo-subnet"
  project = var.project_id
  region  = var.region
}

resource "google_compute_network_attachment" "demo-attachment" {
  name                  = "demo-attachment"
  project               = var.project_id
  region                = var.region
  description           = "Demo network attachment"
  connection_preference = "ACCEPT_AUTOMATIC"

  subnetworks = [
    data.google_compute_subnetwork.demo-subnet.id
  ]
}

# ==================================================================
# Create Datastream private connectivity using network attachment
# ==================================================================

resource "google_datastream_private_connection" "demo-connection" {
  display_name          = "demo-connection"
  project               = var.project_id
  location              = var.region
  private_connection_id = "demo-connection"
  depends_on            = [google_project_iam_member.datastream-sa["roles/datastream.serviceAgent"]]

  psc_interface_config {
    network_attachment = google_compute_network_attachment.demo-attachment.id
  }
}

# ==================================================================
# Create Datastream connection profile for CloudSQL and BigQuery
# ==================================================================
data "google_secret_manager_regional_secret_version" "ds_user_secret_version" {
  secret   = var.ds_user_secret_name
  location = var.region
}


resource "google_datastream_connection_profile" "demo-cloudsql-profile" {
  display_name          = "demo-cloudsql-profile"
  project               = var.project_id
  location              = var.region
  connection_profile_id = "demo-cloudsql-profile"

  postgresql_profile {
    hostname = var.cloudsql_ip
    port     = "5432"
    username = "datastream"
    password = data.google_secret_manager_regional_secret_version.ds_user_secret_version.secret_data
    database = "appdb"
  }

  private_connectivity {
    private_connection = google_datastream_private_connection.demo-connection.id
  }

}

resource "google_datastream_connection_profile" "demo-bq-profile" {
  display_name          = "demo-bq-profile"
  location              = var.region
  connection_profile_id = "demo-bq-profile"
  depends_on = [
    google_project_service_identity.datastream,
    google_project_service.apis["bigquery.googleapis.com"],
  ]

  bigquery_profile {}
}

# ==================================================================
# Create Datastream stream
# ==================================================================

resource "google_datastream_stream" "demo-stream" {
  display_name  = "demo-cloudsql-to-bq"
  project       = var.project_id
  location      = var.region
  stream_id     = "demo-cloudsql-to-bq"
  desired_state = "RUNNING"
  depends_on    = [google_project_iam_member.datastream-sa]

  source_config {
    source_connection_profile = google_datastream_connection_profile.demo-cloudsql-profile.id
    postgresql_source_config {
      max_concurrent_backfill_tasks = 12
      publication                   = "demo_publication"
      replication_slot              = "demo"
      include_objects {
        postgresql_schemas {
          schema = "public"
          postgresql_tables {
            table = "account_balance"
          }
        }
      }
    }
  }

  destination_config {
    destination_connection_profile = google_datastream_connection_profile.demo-bq-profile.id
    bigquery_destination_config {
      data_freshness = "0s"
      merge {}
      source_hierarchy_datasets {
        dataset_template {
          location = var.region
        }
      }
    }
  }

  backfill_all {}

  rule_sets {
    customization_rules {
      bigquery_partitioning {
        ingestion_time_partition { partitioning_time_granularity = "PARTITIONING_TIME_GRANULARITY_DAY" }
      }
    }

    object_filter {
      source_object_identifier {
        postgresql_identifier {
          schema = "public"
          table  = "account_balance"
        }
      }
    }
  }
}



