# Azure Banking System — 3-Tier Architecture with Terraform

Infrastructure as Code for an **API-driven, 3-tier banking system** on Microsoft Azure.
Terraform builds the network, security, load balancing, compute and data tiers.
GitHub Actions deploys it with **OIDC** (no stored password) and keeps the Terraform state in Azure Storage.

> Student project — Cloud Computing program.

![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A51.5-7B42BC?logo=terraform)
![AzureRM](https://img.shields.io/badge/azurerm-4.x-0078D4?logo=microsoftazure)
![GitHub Actions](https://img.shields.io/badge/CI%2FCD-GitHub%20Actions%20%2B%20OIDC-2088FF?logo=githubactions)
![Region](https://img.shields.io/badge/region-Canada%20Central-555)

**Contents:** [Architecture](#architecture) · [Requirements coverage](#requirements-coverage) · [Repository structure](#repository-structure) · [Prerequisites](#prerequisites) · [Deploy](#deploy) · [VM sizes and quota](#vm-sizes-and-quota) · [Outputs](#outputs) · [Test](#test-after-deployment) · [Known limits](#known-limits) · [Clean up](#cost-and-clean-up)

---

## Architecture

```mermaid
flowchart LR
    U([Internet users]) -->|HTTP 80| FLB[Front-end LB<br/>public IP]
    A([DevOps / Azure portal]) --> BAS

    subgraph VNET["VNet 10.20.0.0/16 · Canada Central"]
        direction LR
        subgraph WEB["Web subnet 10.20.2.0/24"]
            WVM[Web VMSS<br/>NGINX · F1als_v7]
        end
        subgraph BIZ["Business subnet 10.20.3.0/24"]
            BLB[Backend LB<br/>10.20.3.10:8080] --> BVM[Business VMSS<br/>F1als_v7]
        end
        subgraph DATA["Data subnet 10.20.4.0/24"]
            DLB[Data LB 10.20.4.10:1433<br/>floating IP · probe 59999]
            SQL1[(SQL Server VM<br/>primary .4)]
            SQL2[(SQL Server VM<br/>secondary .5)]
            DLB --> SQL1
            DLB -.-> SQL2
            SQL1 <-.->|Always On AG| SQL2
        end
        subgraph FWS["AzureFirewallSubnet 10.20.5.0/26"]
            FW[Azure Firewall<br/>egress 80/443/53]
        end
        subgraph BS["AzureBastionSubnet 10.20.6.0/26"]
            BAS[Azure Bastion]
        end
        DNS[[Private DNS<br/>sql-listener.internal.local]]
    end

    FLB --> WVM
    WVM -->|/api/ → 8080| BLB
    BVM -->|1433| DLB
    BVM -.->|egress| FW
    SQL1 -.->|egress| FW
    FW -.-> NET([Internet])
    BAS -.->|SSH / RDP| WVM
    BAS -.->|SSH / RDP| BVM
    BAS -.->|RDP| SQL1
    DNS -.-> DLB
```

Detailed diagram:

![Architecture](docs/architecture.png)

| Tier | Subnet | Resources |
|---|---|---|
| Entry | — | Public **front-end load balancer** (HTTP 80) |
| Web | `10.20.2.0/24` | **Linux VM Scale Set** with NGINX. Serves a page and proxies `/api/` to the business tier |
| Business | `10.20.3.0/24` | Internal **backend load balancer** (`10.20.3.10:8080`) + **Linux VM Scale Set** |
| Data | `10.20.4.0/24` | Internal **data load balancer** (`10.20.4.10:1433`, floating IP, probe 59999) + **2 SQL Server 2022 VMs** (primary `.4`, secondary `.5`) in an availability set |
| Security | `10.20.5.0/26` | **Azure Firewall** (Standard) + policy. Outbound traffic of the business and data tiers |
| Admin | `10.20.6.0/26` | **Azure Bastion**: SSH/RDP to the VMs from the portal. No VM has a public IP |
| Domain | — | **Private DNS zone** `internal.local` → `sql-listener.internal.local` = `10.20.4.10` |
| DMZ | `10.20.1.0/24` | Reserved for future use |

**Request flow:** Internet → front-end LB → web VMSS → backend LB → business VMSS → data LB → SQL Server.

**Security:**
- One NSG per tier. Each tier accepts only traffic from the tier before it, and a final rule denies everything else.
- SSH (22) and RDP (3389) are open only from the Bastion subnet.
- The business and data tiers reach the internet only through the firewall (80, 443 and 53).
- The web tier is not routed to the firewall. Its replies go back through the load balancer, so there is no asymmetric routing.

---

## Requirements coverage

| Requirement (Project 1) | Implemented with | File |
|---|---|---|
| VNet | `azurerm_virtual_network` 10.20.0.0/16 | `network.tf` |
| VNet subnets | 6 subnets: dmz, web, business, data, firewall, bastion | `network.tf` |
| Firewalls | Azure Firewall Standard + policy + NSG per tier | `firewall.tf`, `network.tf` |
| Domain | Private DNS zone `internal.local` | `dns.tf` |
| Bastion host | Azure Bastion (Basic) | `bastion.tf` |
| Front-end gateway load balancer | Public Standard LB, HTTP 80 | `loadbalancers.tf` |
| Web servers (scale set with VMs) | `azurerm_linux_virtual_machine_scale_set.web` | `vmsets.tf` |
| Backend load balancer | Internal Standard LB, port 8080 | `loadbalancers.tf` |
| Business tier servers (scale set with VMs) | `azurerm_linux_virtual_machine_scale_set.business` | `vmsets.tf` |
| Data tier: SQL Servers primary and secondary | 2 Windows VMs with SQL Server 2022 + SQL IaaS extension, data LB | `data.tf`, `loadbalancers.tf` |
| Automated deployment (extra) | GitHub Actions with OIDC, remote state | `deploy-azure.yml`, `backend.tf` |

---

## Repository structure

| File | Purpose |
|---|---|
| `terraform.tf` | Terraform version and providers (`azurerm ~> 4.0`, `random ~> 3.6`) |
| `provider.tf` | azurerm provider and subscription |
| `backend.tf` | Remote state in Azure Storage with Entra ID authentication |
| `main.tf` | Name prefix and resource group `rg-<prefix>` |
| `variables.tf` | All input variables: region, CIDRs, VM sizes, counts, ports, SQL image |
| `network.tf` | VNet, 6 subnets, 3 NSGs, egress route table to the firewall |
| `firewall.tf` | Azure Firewall, public IP, policy, outbound rules |
| `bastion.tf` | Azure Bastion (Basic) and its public IP |
| `loadbalancers.tf` | Front-end (public), business (internal) and data (internal) load balancers |
| `vmsets.tf` | Web and business VM Scale Sets (Ubuntu 22.04 + cloud-init NGINX), passwords, SQL availability set |
| `data.tf` | 2 SQL Server VMs (static IPs, data LB pool) + SQL IaaS Agent extension |
| `dns.tf` | Private DNS zone and the `sql-listener` record |
| `outputs.tf` | App URLs, private IPs, SQL endpoint, sensitive passwords |
| `.github/workflows/deploy-azure.yml` | Manual workflow: `apply` or `destroy` with OIDC |
| `docs/architecture.png` | Architecture diagram |
| `docs/Azure_Banking_System_Terraform_Files.docx` | Description of each Terraform file |
| `terraform.tfvars` | Your values (local only, in `.gitignore`) |

---

## Prerequisites

- An Azure subscription and the Azure CLI (`az login`).
- Terraform **1.5 or later**.
- An SSH key pair: `ssh-keygen -t ed25519`.
- **One time only: the backend and OIDC setup** (the author runs `scripts/bootstrap-backend.sh`, kept locally). It does these steps:

```bash
export MSYS_NO_PATHCONV=1                      # Git Bash only
SUB=$(az account show --query id -o tsv)
# 1. State storage (Entra ID access only, versioning on)
az group create -n rg-dnag-tfstate -l canadacentral
az storage account create -n <stateaccount> -g rg-dnag-tfstate -l canadacentral --sku Standard_LRS \
  --min-tls-version TLS1_2 --allow-blob-public-access false --allow-shared-key-access false
# 2. Entra app + service principal + federated credential (main branch only)
APP_ID=$(az ad app create --display-name github-actions-azure-banking-system --query appId -o tsv)
az ad sp create --id $APP_ID
az ad app federated-credential create --id $APP_ID --parameters '{"name":"github-main",
  "issuer":"https://token.actions.githubusercontent.com",
  "subject":"repo:demanou/Azure-banking-system:ref:refs/heads/main","audiences":["api://AzureADTokenExchange"]}'
# 3. Roles: Contributor on the subscription, Storage Blob Data Contributor on the state account
SP_ID=$(az ad sp show --id $APP_ID --query id -o tsv)
SA_ID=$(az storage account show -n <stateaccount> -g rg-dnag-tfstate --query id -o tsv)
az role assignment create --assignee-object-id $SP_ID --assignee-principal-type ServicePrincipal --role Contributor --scope /subscriptions/$SUB
az role assignment create --assignee-object-id $SP_ID --assignee-principal-type ServicePrincipal --role "Storage Blob Data Contributor" --scope $SA_ID
az role assignment create --assignee-object-id $(az ad signed-in-user show --query id -o tsv) --assignee-principal-type User --role "Storage Blob Data Contributor" --scope $SA_ID
# 4. Container (wait 1-5 min for the roles first)
az storage container create -n tfstate --account-name <stateaccount> --auth-mode login
```

---

## Deploy

### Option 1 — GitHub Actions (recommended)

1. Add these to **Settings → Secrets and variables → Actions**:
   - **Secrets:** `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `ADMIN_SSH_PUBLIC_KEY`
   - **Variables:** `TFSTATE_RESOURCE_GROUP`, `TFSTATE_STORAGE_ACCOUNT`, `TFSTATE_CONTAINER`
2. Open **Actions → Deploy Terraform to Azure → Run workflow**.
3. Choose `apply`, or choose `destroy` to delete everything.

The workflow runs `init`, `validate`, `plan` and `apply`, then shows the outputs.

### Option 2 — From your PC (Git Bash)

Create `terraform.tfvars` (it is not in the repo):

```hcl
subscription_id      = "<your subscription id>"
admin_ssh_public_key = "ssh-ed25519 AAAA... you@pc"   # content of ~/.ssh/id_ed25519.pub
# optional: location = "canadacentral", prefix = "dnag"
```

Then:

```bash
az login
terraform init \
  -backend-config="resource_group_name=rg-dnag-tfstate" \
  -backend-config="storage_account_name=<state storage account>" \
  -backend-config="container_name=tfstate" \
  -backend-config="key=azure-banking-system.tfstate"
terraform plan -out=tfplan
terraform apply tfplan
```

> **Git Bash on Windows:** run `export MSYS_NO_PATHCONV=1` before any `az` command with a path that starts with `/subscriptions/...`.

---

## VM sizes and quota

The project fits a **free account: 4 vCPUs per region** (1 web + 1 business + 2 SQL, 1 vCPU each).

| Variable | Default | Note |
|---|---|---|
| `web_vm_sku` | `Standard_F1als_v7` | 1 vCPU, 2 GB |
| `business_vm_sku` | `Standard_F1als_v7` | 1 vCPU, 2 GB |
| `sql_vm_size` | `Standard_F1als_v7` | 1 vCPU, 2 GB. `Standard_F1as_v7` gives SQL 4 GB with the same vCPU |
| `web_instance_count` / `business_instance_count` | `1` | Raise after a quota increase |

B1s and B1ms had no capacity in Canada Central for this subscription. To check which sizes your subscription can use:

```bash
az vm list-skus -l canadacentral --size Standard_F1 --query "[?restrictions[0]==null].name" -o tsv
```

---

## Outputs

| Output | Value |
|---|---|
| `app_url` | `http://<front-end public IP>` |
| `app_api_url` | `http://<front-end public IP>/api/` (web → business test) |
| `bastion_public_ip` | Public IP of Azure Bastion |
| `azure_firewall_private_ip` | Next hop of the egress route |
| `business_load_balancer_private_ip` | `10.20.3.10` |
| `sql_listener` | `sql-listener.internal.local (10.20.4.10)` |
| `sql_vm_private_ips` | `10.20.4.4`, `10.20.4.5` |
| `sql_vm_admin_password`, `sql_login_password` | Sensitive: `terraform output -raw <name>` |

---

## Test after deployment

```bash
terraform output                             # URLs and private IPs
curl $(terraform output -raw app_url)        # web tier
curl $(terraform output -raw app_api_url)    # web → business
```

Admin access: **Portal → VM (or VMSS instance) → Connect → Bastion**.
Commands inside a VM without SSH: **Portal → Run command**, or `az vmss run-command invoke`.
To check network rules in the portal: **Network Watcher → Connection troubleshoot / IP flow verify**.

| Check | Expected |
|---|---|
| `http://<frontend-ip>/` | Web page with the server name |
| `http://<frontend-ip>/api/` | Business tier page (proves web → business) |
| Business VM → `nc -zv 10.20.4.10 1433` | Port open (after the Always On setup) |
| Web VM → `10.20.4.10:1433` | Blocked by the NSG |
| SSH to any VM from the internet | Impossible (no public IP) |

---

## Known limits

- **Always On availability group:** Terraform creates the two SQL VMs, the data LB (floating IP, probe 59999) and the DNS record. The Windows failover cluster, the availability group and its listener must be configured inside Windows after deployment. Until then, connect to the SQL VMs directly (`10.20.4.4`, `10.20.4.5`).
- **SQL on 1 vCPU / 2 GB** is enough for a lab demo, not for production.
- **Developer edition** (`sqldev-gen2`): free license, dev/test only.

---

## Cost and clean up

Azure Firewall and Bastion are billed by the hour, even with no traffic. Destroy the environment after each demo:

```bash
terraform destroy        # or run the workflow with "destroy"
```

Keep `rg-dnag-tfstate`: it holds the state and costs very little.

---

## Author

**Alain Gilles Demanou Nguena** — Cloud Computing student
GitHub: [demanou](https://github.com/demanou)
