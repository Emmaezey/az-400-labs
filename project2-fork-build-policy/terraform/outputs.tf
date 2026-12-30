output "upstream_repo_url" {
  value = azuredevops_git_repository.upstream.web_url
}

output "fork_repo_url" {
  value = azuredevops_git_repository.fork.web_url
}

output "fork_clone_url" {
  value = azuredevops_git_repository.fork.remote_url
}

output "pipeline_id" {
  value = azuredevops_build_definition.ci.id
}

output "fork_pipeline_id" {
  value = azuredevops_build_definition.fork_ci.id
}
