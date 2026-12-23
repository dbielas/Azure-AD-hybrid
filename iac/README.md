# Infrastructure as Code (Bicep)

Modular Bicep implementation of the **Enterprise Hybrid Cloud & Security Landing Zone** defined in [ADR-001](../Docs/Architecture-Design-Record.md), distilled and hardened from the live lab export.

## Module Layout

| File | Scope | Purpose |
| :--- | :--- | :--- |
| [`main.bicep`](./main.bicep) | Subscription | Orchestrates resource group creation, policy, networking, firewall, monitoring, and BCDR. |
| [`main.bicepparam`](./main.bicepparam) | Parameters | Non-secret lab defaults (`westus2`, RFC 5737 documentation IP for on-prem edge). |
| [`bicepconfig.json`](./bicepconfig.json) | Config | Enforces Bicep linter rules (`no-hardcoded-env-urls`, `no-unused-params`, `secure-parameter-default`). |
| [`modules/network.bicep`](./modules/network.bicep) | Resource Group | Hub, Transit (`vm-testVNET`), and Spoke2 VNets, peerings, UDRs (`-> 10.3.1.4`), least-privilege NSGs, and conditional IKEv2 S2S VPN. |
| [`modules/firewall.bicep`](./modules/firewall.bicep) | Resource Group | `AzFW-Hub` (Standard), `AzFW-Policy-Hub` (L4 AD/SSH rules + L7 SNI FQDN rules), and diagnostic logs to Sentinel. |
| [`modules/monitoring.bicep`](./modules/monitoring.bicep) | Resource Group | `law-hybrid-logs`, Sentinel onboarding, Windows/Security Event DCRs, and 4 scheduled KQL analytics rules. |
| [`modules/bcdr.bicep`](./modules/bcdr.bicep) | Resource Group | `rsv-hybrid-bcdr` Recovery Services Vault with 14-day `AlwaysON` soft delete. |
| [`modules/policy-deny-public-ip.bicep`](./modules/policy-deny-public-ip.bicep) | Subscription | Custom `deny-nic-public-ip` policy definition blocking public IPs on NICs. |
| [`modules/policy-assignment.bicep`](./modules/policy-assignment.bicep) | Resource Group | Assigns `deny-nic-public-ip` to the landing zone resource group. |

## Alignment with ADR-001 (Fixes Applied vs. Raw Export)

- **Removed permissive NSG rules:** Replaced `any-any` lab test rules with least-privilege `Allow-OnPrem-Hybrid` and `Deny-Internet-Inbound`.
- **Enforced single egress path:** Removed the Spoke 2 NAT Gateway so all spoke egress routes through `AzFW-Hub` (`10.3.1.4`) via `RT-Spoke2`.
- **Removed workload Public IPs:** Eliminated leftover test public IPs to match the `deny-nic-public-ip` guardrail.
- **Fixed Azure Firewall IP config:** Bound `AzFW-Hub` explicitly to `AzureFirewallSubnet` and `pip-azfw-hub`.
- **Sanitized all secrets and PII:** Replaced subscription IDs, on-prem public IPs, SSH keys, and VPN PSKs with parameters (`@secure()` for `vpnSharedKey`).

## Local Validation & Deployment

```bash
# Compile & lint locally (no Azure login required)
az bicep build --file iac/main.bicep
az bicep lint --file iac/main.bicep

# Preview changes against a subscription
az deployment sub what-if \
  --location westus2 \
  --template-file iac/main.bicep \
  --parameters iac/main.bicepparam \
  --parameters onPremGatewayIp='<YOUR_ONPREM_IP>' vpnSharedKey='<YOUR_PSK>'

# Deploy
az deployment sub create \
  --location westus2 \
  --template-file iac/main.bicep \
  --parameters iac/main.bicepparam \
  --parameters onPremGatewayIp='<YOUR_ONPREM_IP>' vpnSharedKey='<YOUR_PSK>'
```
