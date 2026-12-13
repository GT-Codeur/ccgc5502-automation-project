resource "terraform_data" "linux_provisioner" {
  for_each   = var.linux_vms
  depends_on = [azurerm_linux_virtual_machine.linux_vm]

  # Re-run the configuration whenever this VM is created or recreated
  triggers_replace = [
    azurerm_linux_virtual_machine.linux_vm[each.key].id,
    var.data_disk_attachment_ids
  ]

  connection {
    type        = "ssh"
    user        = var.linux_admin_username
    private_key = file(var.linux_private_key)
    host        = azurerm_public_ip.linux_pip[each.key].fqdn
    timeout     = "5m"
  }

  provisioner "remote-exec" {
    inline = ["hostname"]
  }

  # Configure this VM with the Ansible playbook (runs on the automation server)
  provisioner "local-exec" {
    working_dir = var.ansible_dir
    environment = {
      ANSIBLE_CONFIG            = "${var.ansible_dir}/ansible.cfg"
      ANSIBLE_HOST_KEY_CHECKING = "False"
    }
    command = <<-EOT
      set -e
      printf '%s\n' '[linux]' ${join(" ", [for k in sort(keys(var.linux_vms)) : azurerm_public_ip.linux_pip[k].fqdn])} > inventory/hosts-${each.key}
      ansible-playbook -i inventory/hosts-${each.key} \
        --limit ${azurerm_public_ip.linux_pip[each.key].fqdn} \
        -u ${var.linux_admin_username} --private-key ${var.linux_private_key} \
        ${var.ansible_playbook}
    EOT
  }
}