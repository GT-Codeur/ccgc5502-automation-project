variable "resource_group_name" {}

variable "location" {}

variable "linux_nic_ids" {
  type = list(string)

  validation {
    condition     = length(var.linux_nic_ids) == 3
    error_message = "Exactly three Linux VM network interface IDs must be provided."
  }
}

variable "linux_ip_conf_names" {
  type = list(string)
}

variable "dns_label_suffix" {}

variable "tags" {
  type = map(string)
}

variable "lb_domain_name_label" {
  description = "DNS label of the load balancer public IP (gives <label>.<region>.cloudapp.azure.com)"
  type        = string
}

variable "prefix" {
  description = "Last 4 digits of the Humber ID, prepended to every resource name"
  type        = string
}