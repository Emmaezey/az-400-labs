###############################################################################
# 1. Two projects: Project2 (upstream, protected) and Team2-Sandbox (forks)
###############################################################################
resource "azuredevops_project" "upstream" {
  name               = var.upstream_project_name
  description        = "AZ-400 lab: upstream project with an automatic build policy on main"
  visibility         = "private"
  version_control    = "Git"
  work_item_template = "Agile"
}

resource "azuredevops_project" "team2" {
  name               = var.team2_project_name
  description        = "AZ-400 lab: Team2 works here, in a fork of the Project2 repo"
  visibility         = "private"
  version_control    = "Git"
  work_item_template = "Agile"
}

###############################################################################
# 2. Upstream repository, seeded with the lab's app and pipeline files
###############################################################################
resource "azuredevops_git_repository" "upstream" {
  project_id     = azuredevops_project.upstream.id
  name           = "inventory-api"
  default_branch = "refs/heads/main"
  initialization {
    init_type = "Clean"
  }
  lifecycle {
    ignore_changes = [initialization]
  }
}

locals {
  lab_root = "${path.module}/.."
  seed_files = toset(concat(
    [for f in fileset(local.lab_root, "app/**") : f if !strcontains(f, "__pycache__") && !strcontains(f, ".pytest_cache")],
    ["pipelines/pr-validation.yml", "pipelines/fork-validation.yml", "pipelines/templates/validation.yml", ".gitignore"],
  ))
}

# ONE definition of the build policy, applied to Project2 AND to Team2's fork.
# Changing a value here changes both, so they can never drift apart.
locals {
  build_policy = {
    blocking                    = true
    manual_queue_only           = false # automatic
    queue_on_source_update_only = true
    valid_duration              = 720
  }
}

# Each file is its own commit. Run apply with -parallelism=1 so the commits
# don't race each other on main.
resource "azuredevops_git_repository_file" "seed" {
  for_each            = local.seed_files
  repository_id       = azuredevops_git_repository.upstream.id
  file                = each.value
  content             = file("${local.lab_root}/${each.value}")
  branch              = "refs/heads/main"
  commit_message      = "Seed ${each.value}"
  overwrite_on_create = true
}

###############################################################################
# 3. Pipeline + the automatic build policy (build validation) on main
###############################################################################
resource "azuredevops_build_definition" "ci" {
  project_id = azuredevops_project.upstream.id
  name       = "inventory-api-ci"

  ci_trigger {
    use_yaml = true
  }

  repository {
    repo_type   = "TfsGit"
    repo_id     = azuredevops_git_repository.upstream.id
    branch_name = "refs/heads/main"
    yml_path    = "pipelines/pr-validation.yml"
  }

  depends_on = [azuredevops_git_repository_file.seed]
}

# THIS is the "automatic build policy". Any PR targeting main, including one
# from a fork, queues inventory-api-ci automatically and cannot complete
# until it passes.
resource "azuredevops_branch_policy_build_validation" "main" {
  project_id = azuredevops_project.upstream.id
  enabled    = true
  blocking   = local.build_policy.blocking

  settings {
    display_name                = "PR build must pass"
    build_definition_id         = azuredevops_build_definition.ci.id
    manual_queue_only           = local.build_policy.manual_queue_only
    queue_on_source_update_only = local.build_policy.queue_on_source_update_only
    valid_duration              = local.build_policy.valid_duration

    scope {
      repository_id  = azuredevops_git_repository.upstream.id
      repository_ref = "refs/heads/main"
      match_type     = "Exact"
    }
  }
}

resource "azuredevops_branch_policy_min_reviewers" "main" {
  project_id = azuredevops_project.upstream.id
  enabled    = true
  blocking   = true

  settings {
    reviewer_count               = var.required_reviewers
    submitter_can_vote           = false
    on_push_reset_approved_votes = true

    scope {
      repository_id  = azuredevops_git_repository.upstream.id
      repository_ref = "refs/heads/main"
      match_type     = "Exact"
    }
  }
}

###############################################################################
# 4. Team2: users, group, and full rights in THEIR OWN project only
###############################################################################
resource "azuredevops_user_entitlement" "team2" {
  for_each             = toset(var.team2_members)
  principal_name       = each.value
  account_license_type = "basic"
}

resource "azuredevops_group" "team2" {
  scope        = azuredevops_project.team2.id
  display_name = "Team2"
  description  = "Independent developers. No contribute rights in Project2."
}

resource "azuredevops_group_membership" "team2_users" {
  count   = length(var.team2_members) > 0 ? 1 : 0
  group   = azuredevops_group.team2.descriptor
  members = [for u in azuredevops_user_entitlement.team2 : u.descriptor]
}

data "azuredevops_group" "team2_contributors" {
  project_id = azuredevops_project.team2.id
  name       = "Contributors"
}

resource "azuredevops_group_membership" "team2_is_contributor_in_sandbox" {
  group   = data.azuredevops_group.team2_contributors.descriptor
  members = [azuredevops_group.team2.descriptor]
  mode    = "add"
}

###############################################################################
# 5. The fork, created in Team2's project from the upstream repo
###############################################################################
resource "azuredevops_git_repository" "fork" {
  project_id           = azuredevops_project.team2.id
  name                 = "inventory-api-fork"
  parent_repository_id = azuredevops_git_repository.upstream.id
  initialization {
    init_type = "Fork"
  }
  depends_on = [azuredevops_git_repository_file.seed]
}

###############################################################################
# 6. Least privilege for Team2 in Project2
#    The exam says Team2 has "no permissions to Project2". In practice a fork
#    PR needs the minimum below: see the project, read the repo, open a PR.
#    Push, branch creation and force push are explicitly denied.
###############################################################################
resource "azuredevops_project_permissions" "team2_view_upstream" {
  project_id = azuredevops_project.upstream.id
  principal  = azuredevops_group.team2.id
  permissions = {
    GENERIC_READ = "Allow" # View project-level information
  }
}

resource "azuredevops_git_permissions" "team2_on_upstream_repo" {
  project_id    = azuredevops_project.upstream.id
  repository_id = azuredevops_git_repository.upstream.id
  principal     = azuredevops_group.team2.id
  permissions = {
    GenericRead           = "Allow" # needed to fork and to see the target
    PullRequestContribute = "Allow" # needed to open the PR from the fork
    GenericContribute     = "Deny"  # cannot push to Project2
    CreateBranch          = "Deny"
    ForcePush             = "Deny"
  }
}

resource "azuredevops_build_definition_permissions" "team2_view_builds" {
  project_id          = azuredevops_project.upstream.id
  principal           = azuredevops_group.team2.id
  build_definition_id = azuredevops_build_definition.ci.id
  permissions = {
    ViewBuilds = "Allow" # see why their PR build failed
  }
}

###############################################################################
# 7. Same build policy on the fork (Contoso requirement: "intermediary changes
#    performed by Team2 on a copy of Project2 will be subject to the same
#    restrictions as the build policy of Project2").
#    Branch policies are NOT inherited by forks, so we apply them as code.
#    Team2 are Contributors in their project, not admins: they cannot edit or
#    bypass these policies.
###############################################################################
resource "azuredevops_build_definition" "fork_ci" {
  project_id = azuredevops_project.team2.id
  name       = "inventory-api-fork-ci"

  ci_trigger {
    use_yaml = true # fork-validation.yml triggers on every branch push
  }

  repository {
    repo_type   = "TfsGit"
    repo_id     = azuredevops_git_repository.fork.id
    branch_name = "refs/heads/main"
    yml_path    = "pipelines/fork-validation.yml"
  }
}

resource "azuredevops_branch_policy_build_validation" "fork_main" {
  project_id = azuredevops_project.team2.id
  enabled    = true
  blocking   = local.build_policy.blocking

  settings {
    display_name                = "PR build must pass (mirrors Project2)"
    build_definition_id         = azuredevops_build_definition.fork_ci.id
    manual_queue_only           = local.build_policy.manual_queue_only
    queue_on_source_update_only = local.build_policy.queue_on_source_update_only
    valid_duration              = local.build_policy.valid_duration

    scope {
      repository_id  = azuredevops_git_repository.fork.id
      repository_ref = "refs/heads/main"
      match_type     = "Exact"
    }
  }
}

resource "azuredevops_branch_policy_min_reviewers" "fork_main" {
  project_id = azuredevops_project.team2.id
  enabled    = true
  blocking   = true

  settings {
    reviewer_count               = var.required_reviewers
    submitter_can_vote           = false
    on_push_reset_approved_votes = true

    scope {
      repository_id  = azuredevops_git_repository.fork.id
      repository_ref = "refs/heads/main"
      match_type     = "Exact"
    }
  }
}

# Team2 must not be able to switch the fork's policies off.
resource "azuredevops_git_permissions" "team2_cannot_edit_fork_policies" {
  project_id    = azuredevops_project.team2.id
  repository_id = azuredevops_git_repository.fork.id
  principal     = azuredevops_group.team2.id
  permissions = {
    EditPolicies            = "Deny"
    PullRequestBypassPolicy = "Deny"
    PolicyExempt            = "Deny"
  }
}
