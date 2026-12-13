# CCGC 5502 Automation Project: Azure Infrastructure with Terraform and Ansible

This project builds a load-balanced web environment in Azure and configures it with a single command. Terraform provisions the infrastructure, then automatically runs an Ansible playbook that configures three Linux web servers.

**Author:** Germain Tegomo · **Course:** CCGC 5502 · **Humber ID:** N10038841

## Contents

- [Architecture](#architecture)
- [What gets deployed](#what-gets-deployed)
- [How the automation works](#how-the-automation-works)
- [Repository structure](#repository-structure)
- [Prerequisites](#prerequisites)
- [Deployment](#deployment)
- [Verification](#verification)
- [Deployment results](#deployment-results)
- [Re-running Ansible on its own](#re-running-ansible-on-its-own)
- [Troubleshooting](#troubleshooting)
- [Security notes](#security-notes)
- [Teardown](#teardown)

## Architecture

![Azure architecture and automation flow](docs/images/architecture.png)

The diagram shows the reference design for the project. The code in this repository differs from it in these ways:

| Area | Reference diagram | This implementation |
|---|---|---|
| Subnets | Separate web and app/database subnets, each with an NSG | One subnet (`10.0.1.0/24`) with one NSG, shared by the Linux and Windows VMs |
| Linux OS | Ubuntu | CentOS 8 |
| PostgreSQL access | Private, inside the virtual network | Public endpoint, with no firewall rules defined |
| PostgreSQL region | Not specified | Canada Central (everything else is in India South Central) |
| Monitoring | VMs send logs to Log Analytics | Workspace and Azure Monitor agents are deployed, but no data collection rule links them |
| Backup | Vault backs up the VMs | Vault is deployed, but no backup policy or protected VM is configured |
| Resource names | `rg-ccgc5502-XXXX` style | Based on `N10038841` or `8841` |

## What gets deployed

| Terraform module | Resources |
|---|---|
| `rgroup-N10038841` | Resource group `rgroup-N10038841` |
| `network-N10038841` | Virtual network (`10.0.0.0/16`), subnet, and NSG allowing inbound TCP 22, 80, 3389 and 5985 |
| `common-N10038841` | Log Analytics workspace, Recovery Services vault, storage account for boot diagnostics |
| `vmlinux-N10038841` | 3 CentOS 8 VMs (`Standard_B1s`) in zones 1, 2 and 3, with public IPs, DNS names, and the Network Watcher and Azure Monitor extensions; also triggers Ansible |
| `vmwindows-N10038841` | 1 Windows Server 2022 VM (`Standard_B2s`) in zone 1, with a public IP, DNS name, WinRM over HTTP, and the antimalware extension |
| `datadisk-N10038841` | One 10 GB data disk attached to each of the 4 VMs |
| `loadbalancer-N10038841` | Standard public load balancer with a DNS name, HTTP health probe, and a port 80 rule across the 3 Linux VMs |
| `database-N10038841` | PostgreSQL 16 Flexible Server (`B_Standard_B1ms`, 32 GB, 7-day backup retention) |

The two VM modules also create availability sets, but no VM uses them: placement relies on availability zones, which Azure does not allow in combination with availability sets.

A random six-character suffix is added to the DNS names and the PostgreSQL server name, so those names change with each fresh deployment.

## How the automation works

1. `terraform apply` creates the Azure resources. State is stored remotely in an Azure Storage container.
2. Once each Linux VM exists and the data disks are attached, a `terraform_data` resource waits until the VM accepts SSH.
3. Terraform writes an inventory file for that VM (`ansible/inventory/hosts-<vm-name>`) and runs the playbook against it.
4. The load balancer sends traffic to each VM whose web page answers the health probe.

Ansible runs again for a VM when that VM is replaced, and for all of them when the data disk attachments change.

The playbook applies four roles, in this order:

| Ansible role | What it configures |
|---|---|
| `profile-N10038841` | Adds a 1500-second idle timeout (`TMOUT`) to `/etc/profile` |
| `user-N10038841` | Creates `user100`, `user200` and `user300` in the `cloudadmins` and `wheel` groups, each with an SSH key pair; downloads `user100`'s private key from VM 1 |
| `datadisk-N10038841` | Partitions the data disk and mounts it persistently by UUID: 4 GB XFS on `/xfs` and 5 GB EXT4 on `/ext4` |
| `webserver-N10038841` | Installs Apache, publishes a page showing the VM's FQDN, enables the service at boot, and opens HTTP in firewalld if it is running |

The web server role also points the CentOS 8 package repositories to the CentOS vault, because CentOS 8 is end-of-life.

## Repository structure

```text
.
├── README.md
├── docs/images/                  # Diagram and screenshots used here
├── terraform/
│   ├── backend.tf                # Remote state location
│   ├── providers.tf              # Provider versions and subscription ID
│   ├── main.tf                   # Settings and module calls
│   ├── outputs.tf
│   └── modules/                  # The eight modules listed above
└── ansible/
    ├── N10038841-playbook.yml
    ├── ansible.cfg
    ├── requirements.yml          # Required Ansible collections
    ├── inventory/
    ├── keys/                     # Downloaded user100 key (not committed)
    └── roles/                    # The four roles listed above
```

## Prerequisites

Run the deployment from Linux, macOS or WSL, since Terraform calls Ansible through a local shell.

| Tool | Version used | Notes |
|---|---|---|
| Terraform | 1.15.7 | 1.4 or later is required |
| Ansible | core 2.16.3 | Stay on 2.16: later versions do not support the Python 3.6 that ships with CentOS 8 |
| Azure CLI | 2.90.0 | Used for authentication |
| jq | 1.7 | Only for re-running Ansible by hand |

You also need:

- An Azure subscription in which you can create resources, with enough VM quota in India South Central
- An RSA SSH key pair without a passphrase. To create one, run `ssh-keygen -t rsa -b 4096`; do not overwrite a key you already use.

## Deployment

### 1. Clone the repository

```bash
git clone https://github.com/GT-Codeur/ccgc5502-automation-project.git
cd ccgc5502-automation-project
```

### 2. Sign in to Azure

```bash
az login
az account set --subscription "<subscription-id>"
```

### 3. Adapt the settings to your environment

Some values are specific to the author's environment. To deploy in your own, change:

| File | Setting | Change to |
|---|---|---|
| `terraform/providers.tf` | `subscription_id` | Your subscription ID |
| `terraform/backend.tf` | `resource_group_name`, `storage_account_name` | Your state storage (step 4) |
| `terraform/main.tf` | `linux_public_key`, `linux_private_key` | Absolute paths to your SSH keys |
| `terraform/main.tf` | `storage_account_name` | A globally unique name |
| `terraform/main.tf` | `administrator_password` | Your own PostgreSQL password |
| `terraform/modules/vmwindows-N10038841/main.tf` | `admin_password` | Your own Windows password |

Do not commit your passwords. See [Security notes](#security-notes).

### 4. Create the remote state storage (first time only)

The state storage is kept separate from the project, so `terraform destroy` does not remove it. Skip this step if it already exists.

```bash
STATE_RG="<state-resource-group>"
STATE_SA="<globally-unique-storage-account>"
STATE_REGION="<azure-region>"

az group create --name "$STATE_RG" --location "$STATE_REGION"
az storage account create --name "$STATE_SA" --resource-group "$STATE_RG" \
  --location "$STATE_REGION" --sku Standard_LRS

# Terraform accesses the state with your Azure identity, which needs this role
az role assignment create \
  --assignee "$(az ad signed-in-user show --query id -o tsv)" \
  --role "Storage Blob Data Contributor" \
  --scope "$(az storage account show --name "$STATE_SA" --resource-group "$STATE_RG" --query id -o tsv)"

az storage container create --name tfstatefiles --account-name "$STATE_SA" --auth-mode login
```

The role assignment can take a few minutes to take effect. If the last command is denied, wait and run it again.

### 5. Install the Ansible collections
This is prerequiste to ensure that you have Ansible collections: community.general and ansible.posix installed. If there are already installed in you environment you can skip this step.
```bash
ansible-galaxy collection install -r ansible/requirements.yml
```

### 6. Deploy

```bash
cd terraform
terraform init
terraform validate
terraform plan
terraform apply
```

Review the plan and enter `yes` to confirm. This one command provisions the infrastructure and configures the Linux VMs. These resources incur Azure charges until you [tear them down](#teardown).

## Verification

Run these commands from the `terraform/` directory.

**List the resources and outputs**

```bash
terraform state list | nl
terraform output
```

**Test the website through the load balancer**

```bash
curl "http://$(terraform output -raw load_balancer_fqdn)"
```

The page shows the FQDN of the VM that answered. Repeat the command to see responses from different VMs.

**Check the configuration of a Linux VM**

```bash
ssh -i ~/.ssh/id_rsa n10038841@<linux-vm-fqdn>

# Then, on the VM:
df -hT /xfs /ext4                  # Mounted data partitions
grep -E '/xfs|/ext4' /etc/fstab    # Persistent mounts
id user100                         # Group membership
tail -n 2 /etc/profile             # Idle timeout
systemctl is-enabled httpd         # Apache starts at boot
```

**Sign in as `user100`**

```bash
ssh -i ../ansible/keys/user100_id_rsa user100@<linux-vm-1-fqdn>
```

This key works on VM 1 only, because each VM generates its own keys.

## Deployment results

These screenshots are from the deployment of December 13, 2026. The DNS suffix for this run was `0zt1ly`.

### Terraform state

The state contains 50 entries, covering all eight modules.

![Terraform state list, entries 1 to 41](docs/images/terraform-state-1.png)

![Terraform state list, entries 11 to 50](docs/images/terraform-state-2.png)

### Terraform outputs

The outputs provide the hostnames, IP addresses and DNS names needed to reach the environment.

![Terraform output, from the Linux FQDNs to the Windows hostnames](docs/images/terraform-output-1.png)

![Terraform output, end of the listing](docs/images/terraform-output-2.png)

### Earlier deployment

The deployment of December 12, 2026 had 48 state entries. The two added since are the load balancer's health probe (`azurerm_lb_probe.http_probe`) and port 80 rule (`azurerm_lb_rule.http_rule`). The DNS suffix also differs (`q0a9ly`), because a new one was generated for the later deployment.

<details>
<summary>Show the screenshots from December 12</summary>

![Earlier Terraform state list, entries 1 to 40](docs/images/earlier-run-state-1.png)

![Earlier Terraform state list, entries 9 to 48](docs/images/earlier-run-state-2.png)

![Earlier Terraform output](docs/images/earlier-run-output.png)

</details>

## Re-running Ansible on its own

To apply a role change without going through Terraform, refresh the inventory and run the playbook. From the `terraform/` directory:

```bash
{ echo '[linux]'; terraform output -json linux_FQDNs | jq -r '.[]'; } > ../ansible/inventory/hosts
cd ../ansible
ansible linux -m ping
ansible-playbook N10038841-playbook.yml
```

Refresh the inventory after each new deployment, since the DNS names change. If your SSH key is not `~/.ssh/id_rsa`, update `private_key_file` in `ansible/ansible.cfg`.

## Troubleshooting

| Problem | What to do |
|---|---|
| `terraform init` returns a 403 error | Check that your account has the **Storage Blob Data Contributor** role on the state storage account |
| The storage account name is already taken | Choose another `storage_account_name` in `terraform/main.tf` |
| A VM size or zone is unavailable | Check your quota, or change the VM size or region in `terraform/main.tf` |
| SSH times out during `apply` | Check that the VM is running and port 22 is reachable, then run `terraform apply` again |
| Ansible fails during `apply` | Fix the cause and run `terraform apply` again; the playbook is re-run on the VMs that failed |
| Ansible reports an unsupported Python version | Use ansible-core 2.16 |
| The load balancer does not respond | Check that `httpd` is running on the Linux VMs: the probe needs an HTTP 200 response on port 80 |

## Security notes

This is a lab environment and is not suitable for production as is. Before any wider use:

- **Remove passwords from the code.** The Windows and PostgreSQL passwords are written in the Terraform files. Use sensitive variables or Azure Key Vault, and replace any password that has been committed.
- **Restrict network access.** The NSG accepts SSH, RDP and WinRM from any address. Limit them to trusted IPs or use Azure Bastion.
- **Encrypt WinRM.** It currently uses HTTP; switch to HTTPS.
- **Make PostgreSQL private.** Use virtual network integration or a private endpoint.
- **Use a supported Linux distribution.** CentOS 8 no longer receives security updates.
- **Protect the Terraform state.** It contains the passwords in plain text, so limit who can read the storage account.

Downloaded private keys and local state files are excluded through `.gitignore`.

## Teardown

From the `terraform/` directory:

```bash
terraform destroy
```

This permanently deletes the VMs, their disks, the database and the Log Analytics workspace. The remote state storage remains and must be deleted separately if you no longer need it.
