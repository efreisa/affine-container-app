# AFFiNE on Azure with Terraform

This Terraform stack deploys:

- Azure Container Apps environment
- One Azure Container App running:
  - AFFiNE (`ghcr.io/toeverything/affine:stable`)
  - Redis sidecar (required by AFFiNE)
- Azure Database for PostgreSQL Flexible Server (managed)
- Azure Files shares mounted into AFFiNE for persistent storage and config
- Log Analytics Workspace for observability

## Prerequisites

- Terraform >= 1.6
- Azure CLI authenticated (`az login`)
- Permissions to create resource groups and services in Azure

## Deploy

1. Create your variables file from the example:

   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```

2. Edit `terraform.tfvars` (mainly `affine_server_host`, `affine_external_url`, `storage_suffix`).

3. Initialize and apply:

   ```bash
   terraform init
   terraform plan
   terraform apply
   ```

4. Get endpoint:

   ```bash
   terraform output container_app_url
   ```

## Restore Procedure

This restore procedure is adapted from the AFFiNE backup and restore guidance and mapped to this Azure deployment.

The stack stores AFFiNE data in two places:

- PostgreSQL Flexible Server for application data
- Azure Files shares for AFFiNE storage and config

To avoid inconsistencies, restore both from the same recovery window.

### 1. Stop writes to AFFiNE

Before restoring, stop the application so no new writes occur during the restore.

At minimum, scale the Container App down to zero before starting the restore:

```bash
az containerapp update \
   --name "$(terraform output -raw container_app_name)" \
   --resource-group "$(terraform output -raw resource_group_name)" \
   --min-replicas 0
```

Wait until no replica is running in Azure Container Apps.

### 2. Take a safety backup first

AFFiNE explicitly recommends taking a backup of the current state before any restore.

Before restoring:

- keep the current PostgreSQL restore point window intact
- keep the current Azure File Share backup recovery points intact
- if needed, export the current AFFiNE configuration from the admin panel

### 3. Restore PostgreSQL first

AFFiNE requires restoring the database before restarting the instance. In this stack, PostgreSQL is managed by Azure, so the restore method is Azure point-in-time restore rather than `pg_restore` inside a container.

Restore the PostgreSQL Flexible Server to the target point in time, using the same recovery window as the file share restore.

Example with Azure CLI:

```bash
az postgres flexible-server restore \
   --resource-group "$(terraform output -raw resource_group_name)" \
   --name "pg-restore-$(date +%Y%m%d%H%M)" \
   --source-server "$(terraform output -raw postgresql_server_name)" \
   --restore-time "2026-04-20T01:55:00Z"
```

After validation, update the application connection string so AFFiNE points to the restored server endpoint.

In this Terraform stack, that means updating the PostgreSQL server reference or the resulting `DATABASE_URL`, then applying Terraform again.

### 4. Restore AFFiNE file storage

AFFiNE documents that blob data must also be restored. In this deployment, blob-like persistent data is stored on Azure Files and mounted into the container at:

- `/root/.affine/storage`
- `/root/.affine/config`

Restore the Azure File Share backup for at least the `affine-storage` share from the same recovery window used for PostgreSQL.

If configuration changes must also be recovered, restore the `affine-config` share from the same timestamp.

You can perform this from the Recovery Services Vault in the Azure portal by restoring:

- `affine-storage`
- optionally `affine-config`

### 5. Repoint the app if PostgreSQL was restored to a new server

Azure PostgreSQL point-in-time restore creates a new server. Before starting AFFiNE again:

- update the Terraform configuration or variables so the app uses the restored PostgreSQL server
- run `terraform apply`
- confirm the resulting `DATABASE_URL` points to the restored server

### 6. Start AFFiNE again

Once PostgreSQL and Azure Files are restored, scale the Container App back up.

```bash
az containerapp update \
   --name "$(terraform output -raw container_app_name)" \
   --resource-group "$(terraform output -raw resource_group_name)" \
   --min-replicas 1
```

If your Terraform variables define a different steady-state replica count, reapply Terraform after the emergency restore actions.

### 7. Validate the restored instance

After restart, verify:

- AFFiNE starts successfully
- expected workspaces and documents are present
- attachments and uploaded files are accessible
- recent configuration is present if `affine-config` was restored
- no migration or connection errors appear in Container App logs

### Important limitation

Azure Database for PostgreSQL Flexible Server backups and Azure File Share backups are independent services. Even when both are restored to the same timestamp window, Azure does not provide a single crash-consistent snapshot across both services.

The safest restore sequence for this stack is therefore:

1. stop AFFiNE
2. restore PostgreSQL to the chosen recovery point
3. restore `affine-storage` and, if needed, `affine-config` to the same recovery point
4. repoint the app to the restored PostgreSQL server
5. start AFFiNE and validate data

## Notes

- `DATABASE_URL` is built automatically and passed as a secret to Container Apps.
- PostgreSQL is opened to Azure services (`0.0.0.0` firewall rule), which is practical for Container Apps egress.
- AFFiNE requires Redis; this stack runs Redis as a sidecar in the same Container App.
- For production hardening, consider:
  - private networking (VNet integration)
  - custom domain + managed certificate
  - Azure Key Vault for secret management
  - backups and monitoring alerts
