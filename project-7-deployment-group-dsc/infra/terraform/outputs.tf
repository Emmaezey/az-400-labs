output "resource_group" {
  value = azurerm_resource_group.rg.name
}

output "automation_account_name" {
  value = azurerm_automation_account.aa.name
}

output "dsc_node_configuration" {
  value = local.node_config_name
}

output "site_urls" {
  value = [for k, p in azurerm_public_ip.pip : "http://${p.fqdn}/app/"]
}
