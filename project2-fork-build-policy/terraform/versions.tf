terraform {
  required_version = ">= 1.6"
  required_providers {
    azuredevops = {
      source  = "microsoft/azuredevops"
      version = "~> 1.16"
    }
  }
}

# Auth comes from environment variables, never from code:
#   export AZDO_ORG_SERVICE_URL="https://dev.azure.com/<your-org>"
#   export AZDO_PERSONAL_ACCESS_TOKEN="<PAT with Full access, lab only>"
provider "azuredevops" {}
