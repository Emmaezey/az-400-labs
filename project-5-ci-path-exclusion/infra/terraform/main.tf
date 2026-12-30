# Optional: the same Azure DevOps setup as scripts/setup-azdo.sh, as code.
# Two-step apply because the pipeline needs azure-pipelines.yml in the repo first:
#   terraform init
#   terraform apply -target=azuredevops_git_repository.repo   # then push the lab to the repo
#   terraform apply
# Auth: export AZDO_ORG_SERVICE_URL=https://dev.azure.com/<org>  AZDO_PERSONAL_ACCESS_TOKEN=<pat>

terraform {
  required_version = ">= 1.6"
  required_providers {
    azuredevops = {
      source  = "microsoft/azuredevops"
      version = "~> 1.0"
    }
  }
}

provider "azuredevops" {}

variable "project_name" {
  type    = string
  default = "Project5-tf"
}

resource "azuredevops_project" "p5" {
  name               = var.project_name
  visibility         = "private"
  version_control    = "Git"
  work_item_template = "Agile"
}

resource "azuredevops_git_repository" "repo" {
  project_id = azuredevops_project.p5.id
  name       = "project5-repo"
  initialization {
    init_type = "Clean"
  }
  lifecycle {
    ignore_changes = [initialization]
  }
}

resource "azuredevops_build_definition" "ci" {
  project_id = azuredevops_project.p5.id
  name       = "project5-ci"

  # use_yaml = true means the trigger block in azure-pipelines.yml (with paths.exclude) is the source of truth.
  # To manage the filter here instead, set use_yaml = false and add an override block with
  # path_filter { exclude = ["/folder1"] } (that is the classic-UI "override the YAML trigger" setting).
  ci_trigger {
    use_yaml = true
  }

  repository {
    repo_type   = "TfsGit"
    repo_id     = azuredevops_git_repository.repo.id
    branch_name = "refs/heads/main"
    yml_path    = "azure-pipelines.yml"
  }
}

resource "azuredevops_branch_policy_build_validation" "pr" {
  project_id = azuredevops_project.p5.id
  enabled    = true
  blocking   = true

  settings {
    display_name        = "Project5 PR validation"
    build_definition_id = azuredevops_build_definition.ci.id
    valid_duration      = 720
    filename_patterns   = ["/*", "!/folder1/*"]

    scope {
      repository_id  = azuredevops_git_repository.repo.id
      repository_ref = azuredevops_git_repository.repo.default_branch
      match_type     = "Exact"
    }
  }
}

output "repo_url" {
  value = azuredevops_git_repository.repo.remote_url
}

output "pipeline_id" {
  value = azuredevops_build_definition.ci.id
}
