output "acr_login_server" {
  value = azurerm_container_registry.acr.login_server
}

output "acr_id" {
  value = azurerm_container_registry.acr.id
}

output "aks_name" {
  value = var.deploy_aks ? azurerm_kubernetes_cluster.aks[0].name : ""
}
