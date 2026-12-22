# Runs without Azure: the provider is mocked, so these check the configuration only.
mock_provider "azurerm" {
  mock_data "azurerm_resource_group" {
    defaults = {
      id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test"
      location = "uksouth"
    }
  }

  mock_data "azurerm_user_assigned_identity" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-test"
    }
  }
}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
  environment     = "dev"
  container_image = "example.azurecr.io/api@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
}

run "runs_the_pinned_image_as_a_single_replica" {
  command = plan

  assert {
    condition     = azurerm_container_app.api.template[0].container[0].image == var.container_image
    error_message = "The app must run exactly the image it was given."
  }

  assert {
    condition     = azurerm_container_app.api.template[0].max_replicas == 1
    error_message = "The app must not scale past one replica while tasks are held in memory."
  }

  assert {
    condition     = one(azurerm_container_app.api.registry).server == "example.azurecr.io"
    error_message = "The registry must come from the image reference."
  }
}

run "rejects_a_second_replica" {
  command = plan

  variables {
    max_replicas = 2
  }

  expect_failures = [var.max_replicas]
}

run "rejects_an_image_tag" {
  command = plan

  variables {
    container_image = "example.azurecr.io/api:latest"
  }

  expect_failures = [var.container_image]
}
