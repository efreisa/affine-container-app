terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "azurerm" {
  features {}
}

locals {
  name_prefix = lower(replace(var.project_name, "_", "-"))

  tags = {
    project     = var.project_name
    environment = var.environment
    managed_by  = "terraform"
  }
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name_prefix}-${var.environment}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "law-${local.name_prefix}-${var.environment}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

resource "azurerm_container_app_environment" "this" {
  name                       = "cae-${local.name_prefix}-${var.environment}"
  location                   = azurerm_resource_group.this.location
  resource_group_name        = azurerm_resource_group.this.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  tags                       = local.tags
}

resource "random_password" "pg_admin_password" {
  length           = 24
  special          = true
  override_special = "!@#$%&*()-_=+[]{}<>:?"
}

resource "azurerm_postgresql_flexible_server" "this" {
  name                   = "pg-${local.name_prefix}-${var.environment}"
  resource_group_name    = azurerm_resource_group.this.name
  location               = azurerm_resource_group.this.location
  version                = var.postgres_version
  administrator_login    = var.postgres_admin_username
  administrator_password = random_password.pg_admin_password.result

  zone                          = var.postgres_zone
  storage_mb                    = var.postgres_storage_mb
  sku_name                      = var.postgres_sku_name
  backup_retention_days         = 30
  public_network_access_enabled = true

  tags = local.tags
}

resource "azurerm_postgresql_flexible_server_database" "affine" {
  name      = var.postgres_database_name
  server_id = azurerm_postgresql_flexible_server.this.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

resource "azurerm_postgresql_flexible_server_firewall_rule" "allow_azure_services" {
  name             = "allow-azure-services"
  server_id        = azurerm_postgresql_flexible_server.this.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}

resource "azurerm_storage_account" "this" {
  name                     = "st${replace(local.name_prefix, "-", "")}${var.storage_suffix}"
  resource_group_name      = azurerm_resource_group.this.name
  location                 = azurerm_resource_group.this.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"
  tags                     = local.tags
}

resource "azurerm_storage_share" "affine_storage" {
  name                 = "affine-storage"
  storage_account_name = azurerm_storage_account.this.name
  quota                = 100
}

resource "azurerm_storage_share" "affine_config" {
  name                 = "affine-config"
  storage_account_name = azurerm_storage_account.this.name
  quota                = 10
}

resource "azurerm_recovery_services_vault" "this" {
  name                = "rsv-${local.name_prefix}-${var.environment}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "Standard"
  soft_delete_enabled = true
  tags                = local.tags
}

resource "azurerm_backup_policy_file_share" "this" {
  name                = "policy-${local.name_prefix}-${var.environment}"
  resource_group_name = azurerm_resource_group.this.name
  recovery_vault_name = azurerm_recovery_services_vault.this.name
  timezone            = "UTC"

  backup {
    frequency = "Daily"
    time      = "02:00"
  }

  retention_daily {
    count = 30
  }
}

resource "azurerm_backup_container_storage_account" "this" {
  resource_group_name = azurerm_resource_group.this.name
  recovery_vault_name = azurerm_recovery_services_vault.this.name
  storage_account_id  = azurerm_storage_account.this.id
}

resource "azurerm_backup_protected_file_share" "affine_storage" {
  resource_group_name       = azurerm_resource_group.this.name
  recovery_vault_name       = azurerm_recovery_services_vault.this.name
  source_storage_account_id = azurerm_storage_account.this.id
  source_file_share_name    = azurerm_storage_share.affine_storage.name
  backup_policy_id          = azurerm_backup_policy_file_share.this.id

  depends_on = [
    azurerm_backup_container_storage_account.this,
    azurerm_storage_share.affine_storage,
  ]
}

resource "azurerm_container_app_environment_storage" "affine_storage" {
  name                         = "affine-storage"
  container_app_environment_id = azurerm_container_app_environment.this.id
  account_name                 = azurerm_storage_account.this.name
  share_name                   = azurerm_storage_share.affine_storage.name
  access_key                   = azurerm_storage_account.this.primary_access_key
  access_mode                  = "ReadWrite"
}

resource "azurerm_container_app_environment_storage" "affine_config" {
  name                         = "affine-config"
  container_app_environment_id = azurerm_container_app_environment.this.id
  account_name                 = azurerm_storage_account.this.name
  share_name                   = azurerm_storage_share.affine_config.name
  access_key                   = azurerm_storage_account.this.primary_access_key
  access_mode                  = "ReadWrite"
}

locals {
  postgres_fqdn = azurerm_postgresql_flexible_server.this.fqdn
  database_url  = "postgresql://${urlencode(var.postgres_admin_username)}:${urlencode(random_password.pg_admin_password.result)}@${local.postgres_fqdn}:5432/${var.postgres_database_name}?sslmode=require"
  affine_external_host = trimsuffix(
    trimprefix(trimprefix(var.affine_external_url, "https://"), "http://"),
    "/"
  )
}

resource "azurerm_container_app" "affine" {
  name                         = "ca-${local.name_prefix}-${var.environment}"
  container_app_environment_id = azurerm_container_app_environment.this.id
  resource_group_name          = azurerm_resource_group.this.name
  revision_mode                = "Single"
  tags                         = local.tags

  secret {
    name  = "database-url"
    value = local.database_url
  }

  ingress {
    external_enabled = true
    target_port      = 3010

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = var.min_replicas
    max_replicas = var.max_replicas

    container {
      name   = "affine"
      image  = var.affine_image
      cpu    = var.affine_cpu
      memory = var.affine_memory
      command = [
        "sh",
        "-c",
        "node -e \"const net=require('net');const started=Date.now();(function waitRedis(){const s=net.connect(6379,'127.0.0.1');s.on('connect',()=>{s.end();process.exit(0);});s.on('error',()=>{if(Date.now()-started>120000){console.error('Redis not reachable on 127.0.0.1:6379');process.exit(1);}setTimeout(waitRedis,1000);});})();\" && node ./scripts/self-host-predeploy.js && exec node ./dist/main.js"
      ]

      env {
        name        = "DATABASE_URL"
        secret_name = "database-url"
      }

      env {
        name  = "REDIS_SERVER_HOST"
        value = "127.0.0.1"
      }

      env {
        name  = "REDIS_SERVER_PORT"
        value = "6379"
      }

      env {
        name  = "AFFINE_SERVER_PORT"
        value = "3010"
      }

      env {
        name  = "AFFINE_SERVER_HOST"
        value = var.affine_server_host
      }

      env {
        name  = "AFFINE_SERVER_EXTERNAL_URL"
        value = var.affine_external_url
      }

      env {
        name  = "AFFINE_SERVER_HTTPS"
        value = var.affine_server_https ? "true" : "false"
      }

      env {
        name  = "AFFINE_INDEXER_ENABLED"
        value = var.affine_indexer_enabled ? "true" : "false"
      }

      volume_mounts {
        name = "affine-storage"
        path = "/root/.affine/storage"
      }

      volume_mounts {
        name = "affine-config"
        path = "/root/.affine/config"
      }
    }

    container {
      name   = "redis"
      image  = "redis:7-alpine"
      cpu    = 0.25
      memory = "0.5Gi"
    }

    volume {
      name         = "affine-storage"
      storage_name = azurerm_container_app_environment_storage.affine_storage.name
      storage_type = "AzureFile"
    }

    volume {
      name         = "affine-config"
      storage_name = azurerm_container_app_environment_storage.affine_config.name
      storage_type = "AzureFile"
    }
  }

  depends_on = [
    azurerm_postgresql_flexible_server_firewall_rule.allow_azure_services,
    azurerm_postgresql_flexible_server_database.affine
  ]
}

resource "azurerm_container_app_custom_domain" "affine" {
  count            = var.affine_server_https ? 1 : 0
  name             = local.affine_external_host
  container_app_id = azurerm_container_app.affine.id

  lifecycle {
    # Essential for managed certificates to prevent recreation
    ignore_changes = [certificate_binding_type, container_app_environment_certificate_id]
  }
}
