# Azure Secure Landing Zone (Terraform)

[![CI](https://github.com/SaTliX/azure-secure-landing-zone/actions/workflows/ci.yml/badge.svg)](https://github.com/SaTliX/azure-secure-landing-zone/actions/workflows/ci.yml)
![Terraform](https://img.shields.io/badge/Terraform-1.17-7B42BC)
![azurerm](https://img.shields.io/badge/azurerm-5.16-0078D4)
![Region](https://img.shields.io/badge/region-Switzerland%20North-red)

**A private-by-default Azure foundation in Terraform: hub-spoke network with
deny-by-default NSGs, Key Vault and storage behind private endpoints, a keyless
workload identity, central logging and Azure Policy guardrails. Every security
property is a unit test, and CI proves the tests catch regressions.**

> Résumé en français : socle Azure sécurisé en Terraform (réseau hub-spoke
> fermé par défaut, Key Vault et stockage accessibles seulement par endpoints
> privés, identité managée sans secret, journalisation centralisée, Azure
> Policy). Chaque propriété de sécurité est vérifiée par un test, et la CI
> prouve que les tests détectent un affaiblissement du code.

## Architecture

```mermaid
flowchart LR
  subgraph hub["Hub VNet 10.10.0.0/16"]
    MGMT["snet-management<br/>closed unless an admin /24 is set"]
    PE["snet-private-endpoints"]
  end
  subgraph spoke["Spoke VNet 10.20.0.0/16"]
    APP["snet-app<br/>workload (managed identity)"]
  end
  APP -- "443 only" --> PE
  hub <-- "peering, no transit" --> spoke
  PE --> KV[("Key Vault<br/>RBAC, purge protection,<br/>no public access")]
  PE --> ST[("Storage<br/>no account keys,<br/>no public access")]
  subgraph mon["Monitoring"]
    LAW[("Log Analytics")]
    FL[("Flow logs storage")]
  end
  KV -. audit .-> LAW
  ST -. blob logs .-> LAW
  hub -. "VNet flow logs" .-> FL
  spoke -. "VNet flow logs" .-> FL
  FL -. traffic analytics .-> LAW
  POL["Azure Policy (Deny)<br/>on every resource group"] -.-> KV
  POL -.-> ST
```

| Module | What it builds | Key controls |
|---|---|---|
| [`network`](modules/network) | Hub and spoke VNets, subnets, NSGs, peering, private DNS, VNet flow logs | Deny-all inbound **and** outbound, no default outbound access, no public IP, no transit peering |
| [`key-vault`](modules/key-vault) | Key Vault + private endpoint | Azure RBAC, purge protection, public access off, no trusted-service bypass, audit logs |
| [`storage`](modules/storage) | Storage account, container + private endpoint | Entra ID only (keys and SAS off), public access off, copies limited to Private Link, versioning and soft delete |
| [`monitoring`](modules/monitoring) | Log Analytics, Activity Log export, flow log storage | 90-day retention (validated), daily ingestion cap, workspace keys off |
| [`governance`](modules/governance) | Azure Policy assignments on each resource group | Allowed locations (Switzerland), owner tag, and Key Vault / storage baselines in **Deny** mode |
| [root](main.tf) | Resource groups per concern, workload identity | Two reader roles, each scoped to one resource |

## How it is tested

No Azure subscription is needed to check this repository: CI runs everything
against a mocked provider.

| Job | What it proves |
|---|---|
| `terraform fmt`, `validate` | Formatting and schema validity against azurerm 5.16 (providers pinned by the lock file) |
| `terraform test` (20 runs) | Each security property per module, least privilege, and 7 kinds of bad input refused at plan time (admin access from `0.0.0.0/0`, region outside Switzerland, overlapping ranges, short log retention, …) |
| **Mutation jobs** (7) | CI weakens the code on purpose (purge protection off, Key Vault public, storage keys back on, deny-all removed, Contributor role, …) and requires the test suite to **fail**. A test suite that passes on weakened code proves nothing. |
| tflint | Terraform and azurerm lint rules |
| Checkov | Security scan of the landing zone; every skip is justified inline and in the design review |
| Checkov on [`examples/insecure`](examples/insecure) | A deliberately insecure configuration must **fail** the same gate |
| gitleaks | No secrets in the history |

## Security review

[`docs/design-review.md`](docs/design-review.md) has the threat model and 13
findings and decisions (Z-1 to Z-13). Three that came out of building it:

- Azure's default NSG rules allow all VNet traffic and all outbound Internet
  traffic, so an NSG with only allow rules is not deny-by-default (Z-1).
- Checkov reports a private storage account as public: it reads an attribute
  that azurerm 5 renamed. The real property is asserted by a test instead of
  being trusted to the scanner (Z-5).
- Azure creates a Network Watcher per region on its own and refuses a second
  one, so declaring it as a resource would fail on a real subscription (Z-4).

## Usage

Requirements: Terraform 1.9+ (developed with 1.17), Azure CLI signed in
(`az login`), rights to create resources and role assignments.

```bash
cp backend.hcl.example backend.hcl            # remote state, Entra ID auth
cp terraform.tfvars.example terraform.tfvars  # subscription_id, owner
terraform init -backend-config=backend.hcl
terraform plan -out tfplan
terraform apply tfplan
```

On a subscription that already has resources, start with
`policy_effect = "Audit"` and switch to `Deny` once the compliance report is clean.

Run the tests locally:

```bash
terraform init -backend=false
terraform test
```

### Cost

Not deployed for this repository. Rough estimate for the default
configuration: around 20 to 30 CHF a month, mostly the two private endpoints
and log ingestion (capped at 1 GB a day). There is no VM, firewall or Bastion.

## Status and limits

- [x] Modules, input validation, unit and mutation tests, CI
- [ ] `plan`/`apply` against a real subscription (Z-11), then disable keys on the flow log account (Z-7)
- [ ] Customer-managed keys (Z-9)
- [ ] Egress through Azure Firewall for workloads that need updates (Z-12)
- [ ] GitHub Actions deployment with OIDC (no stored credentials)

## Tech stack

Terraform 1.17 · azurerm 5.16 · Azure (VNet, NSG, Private Link, Private DNS, Key Vault, Storage, Log Analytics, Network Watcher, Azure Policy, Managed Identity, RBAC) · terraform test · tflint · Checkov · gitleaks · GitHub Actions

## License

[MIT](LICENSE)
