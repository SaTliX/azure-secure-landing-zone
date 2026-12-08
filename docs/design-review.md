# Design review

What each part of the landing zone defends against, the decisions taken while
building it, and what is still open. Items marked **Open** are known gaps,
not oversights.

## Threat model

| Threat | Control | Where | Proven by |
|---|---|---|---|
| Data exfiltration from storage over the Internet | Public network access disabled, firewall deny, private endpoint only, copies limited to Private Link | `modules/storage` | `tests/storage.tftest.hcl`, mutation job |
| Stolen storage account key or SAS token | Account keys disabled: Entra ID only | `modules/storage` | `tests/storage.tftest.hcl`, mutation job |
| Secrets read from outside the network | Key Vault public access disabled, firewall deny with no trusted-service bypass | `modules/key-vault` | `tests/key_vault.tftest.hcl`, mutation job |
| Admin (or attacker with admin rights) destroys secrets for good | Purge protection, 90-day soft delete | `modules/key-vault` | `tests/key_vault.tftest.hcl`, mutation job |
| Ransomware-style deletion or overwrite of blobs | Versioning, blob and container soft delete | `modules/storage` | `tests/storage.tftest.hcl` |
| Lateral movement between subnets | Deny-all NSG rules in both directions; only app to private endpoints on 443 | `modules/network` | `tests/network.tftest.hcl`, mutation job |
| RDP/SSH exposed to the Internet | No public IP; management NSG closed unless a range of /24 or smaller is given | `modules/network`, `variables.tf` | `tests/network.tftest.hcl`, `tests/root.tftest.hcl`, mutation job |
| Over-privileged application identity | Managed identity with two data-plane reader roles, each on one resource | `main.tf` | `tests/root.tftest.hcl`, mutation job |
| Someone undoes the baseline in the portal | Azure Policy (Deny) on every resource group | `modules/governance` | `tests/root.tftest.hcl` |
| Data stored outside Switzerland | Region variable limited to Switzerland North/West, plus the Allowed locations policy | `variables.tf`, `modules/governance` | `tests/root.tftest.hcl` |
| An attack goes unnoticed | Activity Log, NSG events, Key Vault audit and blob logs in one workspace; VNet flow logs with traffic analytics | `modules/monitoring`, all modules | `tests/*` (diagnostic settings) |

## Decisions and findings

| # | Finding or decision | Resolution | Status |
|---|---|---|---|
| Z-1 | Azure's built-in NSG rules allow all traffic inside the VNet and all outbound traffic to the Internet. An NSG with only allow rules is not deny-by-default. | Every NSG ends with explicit deny-all rules (priority 4096) inbound and outbound. | Fixed, tested |
| Z-2 | Subnets get implicit outbound Internet access unless told otherwise. | `default_outbound_access_enabled = false` on every subnet. | Fixed, tested |
| Z-3 | Key Vault and storage default to public endpoints. | Public access disabled; private endpoints in the hub with private DNS zones linked to both VNets. | Fixed, tested |
| Z-4 | Azure creates one Network Watcher per region automatically, and refuses a second one. Declaring it as a resource fails on a real subscription. | Read it with a data source (`NetworkWatcher_<region>` in `NetworkWatcherRG`, overridable). | Fixed |
| Z-5 | Checkov's CKV_AZURE_59 reads `public_network_access_enabled`, the azurerm 4 attribute. azurerm 5 replaced it with `public_network_access`, so Checkov reports a private account as public. | Skipped inline with the reason; the real property is asserted by a unit test and a mutation. Scanners lag provider major versions: their verdict needs checking, not just silencing. | Documented |
| Z-6 | NSG flow logs can no longer be created (retired by Microsoft in June 2025). | VNet flow logs on both VNets, with traffic analytics into the workspace. | Fixed |
| Z-7 | The flow log storage account still accepts account keys: support for Network Watcher writing to a keyless account was not verified. | Explicit `shared_access_key_enabled = true` with a comment; SAS tokens limited to one hour; no public access path except trusted services. | **Open**: verify on a real deployment, then disable keys |
| Z-8 | Checkov asks for geo-redundant storage. | ZRS (three zones in the region). GRS would replicate to Switzerland West, which stays in the country, but it is a cost and continuity decision for the workload, not a security baseline. | Accepted |
| Z-9 | No customer-managed keys. | Microsoft-managed keys plus infrastructure (double) encryption. CMK needs a key, a rotation policy and an identity with access: planned as a separate step. | **Open** |
| Z-10 | Built-in policies are found by display name, not GUID. | No GUID to copy wrong; if Microsoft renames a policy, the plan fails loudly instead of assigning the wrong one. | Accepted |
| Z-11 | Unit tests run against a mocked provider: they prove what the code asks Azure for, not that Azure accepts it. Values computed by Azure (IDs, URIs) are unknown at plan time and cannot be asserted. | Tests cover configured values and input validation; mutation jobs prove they catch regressions. A real `plan`/`apply` against a subscription is the remaining step. | **Open** |
| Z-12 | No egress path: workloads in the spoke cannot reach the Internet at all (no NAT gateway, no firewall). | Intended for this baseline (it also blocks exfiltration). A workload that needs updates gets Azure Firewall or a NAT gateway with FQDN filtering in the hub. | Accepted |
| Z-13 | Overlapping hub and spoke ranges only fail at apply time, when the peering is created. | Cross-variable validation refuses overlaps at plan time (one range inside the other, in either direction). | Fixed, tested |

## Not in scope

- Subscription vending and management groups (this deploys into one existing subscription).
- Microsoft Defender for Cloud plans and Microsoft Sentinel (paid; the workspace is ready for them).
- Azure Bastion and jump hosts (the management subnet is reserved for them).
