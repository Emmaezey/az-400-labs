output "sonar_url" {
  value = "http://${azurerm_container_group.sonar.fqdn}:9000"
}

output "resource_group" {
  value = azurerm_resource_group.rg.name
}
