terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.40"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Bootstrap uses local state by default — it is the chicken-and-egg step that
  # creates the remote state backend used by the main configuration.
}

provider "azurerm" {
  features {}

  # The state account has storage keys turned off, so sign in with Entra ID.
  storage_use_azuread = true
  subscription_id     = var.subscription_id
}

data "azurerm_subscription" "current" {}

locals {
  environments = ["dev", "test", "prod"]

  state_sa_name = lower(replace(
    "st${var.project}tf${random_string.suffix.result}", "-", ""
  ))
}

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
  numeric = true
}

# ---------------------------------------------------------------------------
# Remote state backend (storage account + blob container)
# ---------------------------------------------------------------------------
resource "azurerm_resource_group" "state" {
  name     = "rg-${var.project}-tfstate"
  location = var.location
  tags     = var.tags
}

# GitHub's hosted runners have no fixed address, so a network rule would lock the
# pipeline out. Access needs an Azure sign-in with a role on one container: storage
# keys and anonymous access are both off. Private runners would remove this exception.
#trivy:ignore:AZU-0012
resource "azurerm_storage_account" "state" {
  name                            = local.state_sa_name
  resource_group_name             = azurerm_resource_group.state.name
  location                        = azurerm_resource_group.state.location
  account_tier                    = "Standard"
  account_replication_type        = "GRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false
  public_network_access_enabled   = true
  tags                            = var.tags

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }
  }
}

# One container per environment, so dev cannot read or change prod's state.
resource "azurerm_storage_container" "state" {
  for_each = toset(local.environments)

  name                  = "tfstate-${each.value}"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

# ---------------------------------------------------------------------------
# GitHub OIDC: one user-assigned identity per environment (no client secrets)
# ---------------------------------------------------------------------------
resource "azurerm_user_assigned_identity" "deploy" {
  for_each = toset(local.environments)

  name                = "id-${var.project}-deploy-${each.value}"
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location
  tags                = var.tags
}

# Federated credential bound to the matching GitHub Environment.
resource "azurerm_federated_identity_credential" "env" {
  for_each = toset(local.environments)

  name                = "github-env-${each.value}"
  resource_group_name = azurerm_resource_group.state.name
  parent_id           = azurerm_user_assigned_identity.deploy[each.value].id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = "https://token.actions.githubusercontent.com"
  subject             = "repo:${var.github_org}/${var.github_repo}:environment:${each.value}"
}

# ---------------------------------------------------------------------------
# One resource group per environment, owned here so deploy identities never need
# subscription-level rights
# ---------------------------------------------------------------------------
resource "azurerm_resource_group" "env" {
  for_each = toset(local.environments)

  name     = "rg-${var.project}-${each.value}"
  location = var.location
  tags     = merge(var.tags, { environment = each.value })
}

# One registry, so test and prod run exactly the image that dev ran.
resource "azurerm_container_registry" "shared" {
  name                = "acr${var.project}${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = var.tags
}

# The identity each running app uses to pull its image. It is created here, with
# its role, so the pipeline never needs permission to grant roles.
resource "azurerm_user_assigned_identity" "app" {
  for_each = toset(local.environments)

  name                = "id-${var.project}-${each.value}"
  resource_group_name = azurerm_resource_group.env[each.value].name
  location            = azurerm_resource_group.env[each.value].location
  tags                = merge(var.tags, { environment = each.value })
}

resource "azurerm_role_assignment" "pull_images" {
  for_each = toset(local.environments)

  scope                = azurerm_container_registry.shared.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.app[each.value].principal_id
}

# ---------------------------------------------------------------------------
# Role assignments: each identity is limited to its own environment
# ---------------------------------------------------------------------------
resource "azurerm_role_assignment" "contributor" {
  for_each = toset(local.environments)

  scope                = azurerm_resource_group.env[each.value].id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.deploy[each.value].principal_id
}

# Lets the pipeline push the image it built. It cannot manage the registry.
resource "azurerm_role_assignment" "push_images" {
  for_each = toset(local.environments)

  scope                = azurerm_container_registry.shared.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.deploy[each.value].principal_id
}

# Read and write this environment's Terraform state only, with no storage keys.
resource "azurerm_role_assignment" "state_blob" {
  for_each = toset(local.environments)

  scope                = azurerm_storage_container.state[each.value].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.deploy[each.value].principal_id
}
