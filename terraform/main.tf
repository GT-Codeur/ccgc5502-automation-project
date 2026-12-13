locals {
  prefix   = "N10038841"
  location = "indiasouthcentral"

  tags = {
    Project        = "CCGC 5502 Automation Project"
    Name           = "germain.tegomo"
    ExpirationDate = "2028-12-31"
    Environment    = "Lab"
  }
}

locals {
  linux_vms = {
    linux-vm-1-8841 = {
      zone = "1"
    }

    linux-vm-2-8841 = {
      zone = "2"
    }

    linux-vm-3-8841 = {
      zone = "3"
    }
  }
}

locals {
  ScheduledScanSettings = {
    isEnabled = "false"
    day       = "7"
    time      = "120"
    scanType  = "Quick"
  }
}

resource "random_string" "dns_suffix" {
  length  = 6
  special = false
  upper   = false
}

module "rgroup-N10038841" {
  source              = "./modules/rgroup-N10038841"
  resource_group_name = "rgroup-N10038841"
  location            = local.location
  tags                = local.tags
}

module "network-N10038841" {
  resource_group_name = module.rgroup-N10038841.resource_group_name
  location            = local.location
  source              = "./modules/network-N10038841"

  virtual_network_name          = "${local.prefix}-VNET"
  subnet_name                   = "${local.prefix}-SUBNET"
  sg_name                       = "${local.prefix}-nsg"
  virtual_network_address_space = ["10.0.0.0/16"]
  subnet_address_space          = ["10.0.1.0/24"]
  nsg_rules = {
    ssh   = { priority = 100, port = "22" }
    http  = { priority = 200, port = "80" }
    rdp   = { priority = 300, port = "3389" }
    winrm = { priority = 400, port = "5985" }
  }
  tags = local.tags
}

module "common-N10038841" {
  source         = "./modules/common-N10038841"
  location       = local.location
  resource_group = module.rgroup-N10038841.resource_group_name

  log_ana_wps_name         = "${local.prefix}-log-analytics-workspace"
  vault_name               = "${local.prefix}-recovery-vault"
  storage_account_name     = "storageaccountn10038841"
  account_replication_type = "LRS"
  account_tier             = "Standard"
  sku                      = "Standard"
  tags                     = local.tags
}

module "vmlinux-N10038841" {
  resource_group             = module.rgroup-N10038841.resource_group_name
  location                   = local.location
  source                     = "./modules/vmlinux-N10038841"
  subnet_id                  = module.network-N10038841.subnet_id
  linux_admin_username       = "n10038841"
  linux_avs                  = "linux-availability-set"
  linux_caching              = "ReadWrite"
  linux_disk_size_gb         = 32
  linux_name                 = "n10038841-u-vm1"
  linux_offer                = "CentOS"
  linux_public_key           = "/home/germainteg/.ssh/id_rsa.pub"
  linux_publisher            = "OpenLogic"
  linux_size                 = "Standard_B1s"
  linux_sku                  = "8_2-gen2"
  linux_storage_account_type = "Standard_LRS"
  linux_version              = "latest"
  dns_label_suffix           = random_string.dns_suffix.result

  network_watcher_name                 = "NetworkWatcherAgentLinux"
  network_watcher_publisher            = "Microsoft.Azure.NetworkWatcher"
  network_watcher_type                 = "NetworkWatcherAgentLinux"
  network_watcher_type_handler_version = "1.0"
  azure_monitor_name                   = "AzureMonitorLinuxAgent"
  azure_monitor_publisher              = "Microsoft.Azure.Monitor"
  azure_monitor_type                   = "AzureMonitorLinuxAgent"
  azure_monitor_type_handler_version   = "1.22"

  linux_private_key        = "/home/germainteg/.ssh/id_rsa"
  ansible_dir              = abspath("${path.root}/../ansible")
  ansible_playbook         = "N10038841-playbook.yml"
  data_disk_attachment_ids = module.datadisk-N10038841.disk_attachment_ids

  storage_account_primary_blob_endpoint = (
    module.common-N10038841.storage_account_primary_blob_endpoint
  )
  sku       = module.common-N10038841.sku
  linux_vms = local.linux_vms
  tags      = local.tags
}

module "vmwindows-N10038841" {
  resource_group_name = module.rgroup-N10038841.resource_group_name
  location            = local.location
  source              = "./modules/vmwindows-N10038841"
  subnet_id           = module.network-N10038841.subnet_id
  windows_avs         = "windows-availability-set"
  nb_count            = 1
  windows_os_image = {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-Datacenter"
    version   = "latest"
  }
  dns_label_suffix                 = random_string.dns_suffix.result
  windows_caching                  = "ReadWrite"
  windows_disk_size_gb             = 128
  windows_storage_account_type     = "StandardSSD_LRS"
  antimalware_name                 = "IaaSAntimalware"
  antimalware_publisher            = "Microsoft.Azure.Security"
  antimalware_type                 = "IaaSAntimalware"
  antimalware_type_handler_version = "1.5"
  ScheduledScanSettings            = local.ScheduledScanSettings
  storage_account_primary_blob_endpoint = (
    module.common-N10038841.storage_account_primary_blob_endpoint
  )
  vm_size = "Standard_B2s"
  tags    = local.tags
  prefix  = local.prefix

}

module "datadisk-N10038841" {
  source = "./modules/datadisk-N10038841"

  resource_group_name = module.rgroup-N10038841.resource_group_name
  location            = "indiasouthcentral"

  vm_ids = concat(
    module.vmlinux-N10038841.linux_vm_ids,
    module.vmwindows-N10038841.windows_vm_ids
  )

  disk_size_gb = 10

  vm_zones = concat(
    module.vmlinux-N10038841.linux_vm_zones,
    module.vmwindows-N10038841.windows_vm_zones
  )
  tags = local.tags
}

module "loadbalancer-N10038841" {
  source = "./modules/loadbalancer-N10038841"

  resource_group_name = module.rgroup-N10038841.resource_group_name
  location            = "indiasouthcentral"

  linux_nic_ids       = module.vmlinux-N10038841.linux_nic_ids
  linux_ip_conf_names = module.vmlinux-N10038841.linux_ip_conf_names

  dns_label_suffix     = random_string.dns_suffix.result
  lb_domain_name_label = "lb-8841-${random_string.dns_suffix.result}"

  tags   = local.tags
  prefix = local.prefix
}

module "database-N10038841" {
  source = "./modules/database-N10038841"

  resource_group_name = module.rgroup-N10038841.resource_group_name
  location            = "canadacentral"

  server_name = "8841-pg-${random_string.dns_suffix.result}"

  administrator_login    = "pgadminuser"
  administrator_password = "P@ssw0rd1234!"

  postgresql_version = "16"
  sku_name           = "B_Standard_B1ms"
  storage_mb         = 32768

  backup_retention_days = 7

  tags   = local.tags
  prefix = local.prefix
}