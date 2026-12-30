# Builds the Project 1 build-agent image:
#   Ubuntu 24.04 + .NET 10 SDK + the licensed Fabrikam Barcode SDK
# and publishes it as a version in an Azure Compute Gallery image definition.
# Managed DevOps Pools then creates agents from this image (no manual agent admin).

packer {
  required_plugins {
    azure = {
      source  = "github.com/hashicorp/azure"
      version = ">= 2.3.0"
    }
  }
}

variable "subscription_id" { type = string }
variable "resource_group" { type = string } # RG that holds the gallery
variable "gallery_name" { type = string }
variable "image_definition" { type = string }
variable "image_version" { type = string } # e.g. 1.0.0
variable "location" { type = string }
variable "sdk_tarball" {
  type    = string
  default = "../../vendor-sdk/dist/fabrikam-barcode-sdk-3.2.0.tar.gz"
}

source "azure-arm" "agent" {
  use_azure_cli_auth = true # uses your `az login` session
  subscription_id    = var.subscription_id

  # Free Canonical base image (Managed DevOps Pools rejects paid base images)
  os_type         = "Linux"
  image_publisher = "Canonical"
  image_offer     = "ubuntu-24_04-lts"
  image_sku       = "server" # Gen2

  location = var.location
  vm_size  = "Standard_D2ads_v5"

  # Packer creates a temporary RG for the build VM and deletes it afterwards.
  shared_image_gallery_destination {
    subscription         = var.subscription_id
    resource_group       = var.resource_group
    gallery_name         = var.gallery_name
    image_name           = var.image_definition
    image_version        = var.image_version
    replication_regions  = [var.location]
    storage_account_type = "Standard_LRS"
  }

  azure_tags = {
    project = "az400-project1"
  }
}

build {
  sources = ["source.azure-arm.agent"]

  provisioner "file" {
    source      = var.sdk_tarball
    destination = "/tmp/fabrikam-sdk.tar.gz"
  }

  provisioner "file" {
    source      = "../../scripts/install-vendor-sdk.sh"
    destination = "/tmp/install-vendor-sdk.sh"
  }

  provisioner "shell" {
    execute_command = "chmod +x {{ .Path }}; sudo -E sh -c '{{ .Vars }} {{ .Path }}'"
    script          = "provision.sh"
  }

  # Generalize the VM. Managed DevOps Pools only accepts generalized images.
  provisioner "shell" {
    execute_command = "chmod +x {{ .Path }}; sudo -E sh -c '{{ .Vars }} {{ .Path }}'"
    inline          = ["/usr/sbin/waagent -force -deprovision+user && export HISTSIZE=0 && sync"]
    inline_shebang  = "/bin/sh -x"
  }
}
