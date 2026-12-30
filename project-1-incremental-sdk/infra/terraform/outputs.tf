output "resource_group" { value = azurerm_resource_group.rg.name }
output "gallery_name" { value = azurerm_shared_image_gallery.gallery.name }
output "image_definition" { value = azurerm_shared_image.agent.name }
output "pool_name" { value = var.deploy_pool ? var.pool_name : "not deployed yet" }
