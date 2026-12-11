output "instance_name" {
  description = "Cloud SQL Auth Proxy instance connection name"
  value       = google_sql_database_instance.main.name
}

output "psc_endpoint_ip" {
  description = "Internal IP of the Cloud SQL PSC endpoint in created vpc"
  value       = google_sql_database_instance.main.settings[0].ip_configuration[0].psc_config[0].psc_auto_connections[0].ip_address
}

output "db_appuser_secret_version" {
  description = "Secret manager version for appuser secret"
  value       = google_secret_manager_regional_secret_version.db-appuser-secret-version.name
}

output "db_ds_user_secret_name" {
  description = "Secret manager resource name for datastream user secret"
  value       = google_secret_manager_regional_secret.db-ds-user-secret.name
}


output "db_ds_user_secret_version" {
  description = "Secret manager version for datastream user secret"
  value       = google_secret_manager_regional_secret_version.db-ds-user-secret-version.name
}