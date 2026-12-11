# Google Cloud Datastream Demo

This repository demonstrates how to use Google Cloud Datastream to replicate changes from Cloud SQL for PostgreSQL to BigQuery using change data capture (CDC).

```mermaid
flowchart LR
    cloudsql["Cloud SQL"] --> psc["Private Service Connect"] --> attachment["Network Attachment"] --> datastream["Datastream"] --> bigquery["BigQuery"]
```


After deployment, the pipeline will keep the source table in Cloud SQL in-sync with the target table in BigQuery

![BigQuery Table](./docs/images/bigquery_results.png)

## Prerequisites

- Install [Terraform](https://developer.hashicorp.com/terraform/tutorials/gcp-get-started/install-cli) 1.17.3 or later.
- Create a Google Cloud project with billing enabled.
- Install the Google Cloud CLI. Sign in with `gcloud auth login` and configure Application Default Credentials for Terraform with `gcloud auth application-default login`.

Run the commands from the repository root in the same shell so the exported variables are available across stages.

## Stage 1 — Set up Cloud SQL

Set your project ID and Cloud SQL passwords for this demo, then initialize and validate the Terraform configuration and save a plan.

```bash
export TF_VAR_project_id='YOUR_PROJECT_ID'
export TF_VAR_db_appuser_password='PASSWORD'
export TF_VAR_db_ds_user_password='PASSWORD'

terraform -chdir=01-setup-cloudsql init
terraform -chdir=01-setup-cloudsql fmt -recursive
terraform -chdir=01-setup-cloudsql validate
terraform -chdir=01-setup-cloudsql plan -out=tfplan
```

This stage creates a VPC and subnet, a Cloud SQL instance with a Private Service Connect endpoint, the `appdb` database, and its users and password secrets.

Review the plan before applying it.

```bash
terraform -chdir=01-setup-cloudsql apply tfplan
```

## Stage 2 — Configure CDC in Cloud SQL

Run the first script as `appuser` to configure replication permissions for the `datastream` login created in Stage 1, create the publication and demo table, and insert sample rows. Run the second script as `datastream` to create the replication slot. Both commands use the regional Secret Manager version names from Stage 1.

```bash
INSTANCE=$(terraform -chdir=01-setup-cloudsql output -raw instance_name)
APPUSER_SECRET_VERSION=$(terraform -chdir=01-setup-cloudsql output -raw db_appuser_secret_version)
DS_USER_SECRET_VERSION=$(terraform -chdir=01-setup-cloudsql output -raw db_ds_user_secret_version)

gcloud sql instances execute-sql "$INSTANCE" \
  --project="$TF_VAR_project_id" \
  --database=appdb \
  --user=appuser \
  --password-secret-version="$APPUSER_SECRET_VERSION" \
  --sql=@02-setup-cloudsql-cdc/run_as_appuser.sql

gcloud sql instances execute-sql "$INSTANCE" \
  --project="$TF_VAR_project_id" \
  --database=appdb \
  --user=datastream \
  --password-secret-version="$DS_USER_SECRET_VERSION" \
  --sql=@02-setup-cloudsql-cdc/run_as_ds_user.sql
```

## Stage 3 — Set up Datastream

Pass the Cloud SQL endpoint IP and the Datastream user's secret name from Stage 1 to this Terraform configuration.

```bash
TF_VAR_cloudsql_ip=$(terraform -chdir=01-setup-cloudsql output -raw psc_endpoint_ip)
TF_VAR_ds_user_secret_name=$(terraform -chdir=01-setup-cloudsql output -raw db_ds_user_secret_name)
export TF_VAR_cloudsql_ip TF_VAR_ds_user_secret_name

terraform -chdir=03-setup-datastream init
terraform -chdir=03-setup-datastream fmt -recursive
terraform -chdir=03-setup-datastream validate
terraform -chdir=03-setup-datastream plan -out=tfplan
```

This stage creates a network attachment in `demo-vpc`, a Datastream private connection, connection profiles for Cloud SQL and BigQuery, and a stream.

Review the plan before applying it.

```bash
terraform -chdir=03-setup-datastream apply tfplan
```

## Clean up

Destroy the Datastream resources first. Review the proposed deletions before applying the saved plan.

```bash
terraform -chdir=03-setup-datastream plan -destroy -out=tfplan-destroy
terraform -chdir=03-setup-datastream apply tfplan-destroy
```

If you're keeping the GCP project, open **BigQuery → Explorer** and locate the dataset that contains the replicated `account_balance` table. Datastream creates or reuses this dataset outside Terraform state, so it remains after the stream is destroyed. Use **Delete dataset** if the dataset was created for this demo and contains only demo data. If the dataset is shared, delete only the demo's `account_balance` table.

Then review and apply the destroy plan for the Cloud SQL stage.

```bash
terraform -chdir=01-setup-cloudsql fmt -recursive
terraform -chdir=01-setup-cloudsql validate
terraform -chdir=01-setup-cloudsql plan -destroy -out=tfplan-destroy
terraform -chdir=01-setup-cloudsql apply tfplan-destroy
```

If you created a project solely for this demo, you can shut it down in Google Cloud after cleanup.
