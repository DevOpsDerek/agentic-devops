variable "subscription_id" {
  type        = string
  description = "Azure subscription ID to deploy into."
}

variable "project" {
  type        = string
  description = "Short project name used as a naming prefix (lowercase alphanumeric)."
  default     = "agenticdevops"

  validation {
    condition     = can(regex("^[a-z0-9]{3,16}$", var.project))
    error_message = "project must be 3-16 lowercase alphanumeric characters."
  }
}

variable "environment" {
  type        = string
  description = "Deployment environment (dev, test, or prod)."

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, prod."
  }
}

variable "container_image" {
  type        = string
  description = "Image to run, as <registry>/<repository>@sha256:<digest>. The pipeline passes the image it has just pushed."

  validation {
    condition     = can(regex("^[a-z0-9]+[.]azurecr[.]io/[a-z0-9/_-]+@sha256:[0-9a-f]{64}$", var.container_image))
    error_message = "container_image must be an Azure Container Registry image pinned by sha256 digest, not by tag."
  }
}

variable "container_target_port" {
  type        = number
  description = "Port the container listens on for ingress."
  default     = 8080
}

variable "min_replicas" {
  type        = number
  description = "Minimum number of container replicas. 0 lets the app scale to zero, which clears its in-memory tasks."
  default     = 1

  validation {
    condition     = contains([0, 1], var.min_replicas)
    error_message = "min_replicas must be 0 or 1."
  }
}

variable "max_replicas" {
  type        = number
  description = "Maximum number of container replicas. Must stay at 1 while tasks are held in memory (docs/adr/0001-single-replica.md)."
  default     = 1

  validation {
    condition     = var.max_replicas == 1
    error_message = "max_replicas must be 1: tasks are held in memory, so a second replica would return different data. See docs/adr/0001-single-replica.md."
  }
}

variable "cpu" {
  type        = number
  description = "vCPU allocated to the container app."
  default     = 0.5
}

variable "memory" {
  type        = string
  description = "Memory allocated to the container app (e.g. '1Gi')."
  default     = "1Gi"
}

variable "log_retention_days" {
  type        = number
  description = "Log Analytics workspace retention in days."
  default     = 30
}

variable "tags" {
  type        = map(string)
  description = "Additional resource tags."
  default     = {}
}
