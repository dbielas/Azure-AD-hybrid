targetScope = 'subscription'

@description('Azure region for the hybrid landing zone.')
param location string = 'westus2'

@description('Target resource group name for the hybrid landing zone.')
param resourceGroupName string = 'rg-hybrid-landing-zone'

@description('On-premises Active Directory subnet CIDR.')
param onPremAddressPrefix string = '10.0.2.0/24'

@description('On-premises RRAS VPN public IP (RFC 5737 documentation IP by default).')
param onPremGatewayIp string = '203.0.113.10'

@description('Private IP of the Hub Azure Firewall for UDR next-hop routing.')
param firewallPrivateIp string = '10.3.1.4'

@description('Deploy the Route-Based S2S VPN Gateway and IPsec connection.')
param deployVpnGateway bool = true

@description('Deploy Azure Firewall Standard and Hub Firewall Policy.')
param deployFirewall bool = true

@description('Pre-shared key for the IKEv2 S2S IPsec tunnel. Supply at deployment time via CLI or Key Vault.')
@secure()
param vpnSharedKey string = ''

@description('Resource tags applied across all landing zone resources.')
param tags object = {
  Environment: 'Lab'
  Architecture: 'Hybrid-Landing-Zone'
  ManagedBy: 'Bicep'
}

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: resourceGroupName
  location: location
  tags: tags
}

module policyDef './modules/policy-deny-public-ip.bicep' = {
  name: 'deploy-policy-deny-public-ip'
}

module policyAssign './modules/policy-assignment.bicep' = {
  name: 'assign-policy-deny-public-ip'
  scope: rg
  params: {
    policyDefinitionId: policyDef.outputs.policyDefinitionId
  }
}

module monitoring './modules/monitoring.bicep' = {
  name: 'deploy-monitoring-sentinel'
  scope: rg
  params: {
    location: location
    tags: tags
  }
}

module network './modules/network.bicep' = {
  name: 'deploy-hybrid-network'
  scope: rg
  params: {
    location: location
    onPremAddressPrefix: onPremAddressPrefix
    onPremGatewayIp: onPremGatewayIp
    firewallPrivateIp: firewallPrivateIp
    deployVpnGateway: deployVpnGateway
    vpnSharedKey: vpnSharedKey
    tags: tags
  }
}

module firewall './modules/firewall.bicep' = if (deployFirewall) {
  name: 'deploy-hub-firewall'
  scope: rg
  params: {
    location: location
    firewallSubnetId: network.outputs.firewallSubnetId
    workspaceId: monitoring.outputs.workspaceId
    onPremAddressPrefix: onPremAddressPrefix
    tags: tags
  }
}

module bcdr './modules/bcdr.bicep' = {
  name: 'deploy-bcdr-vault'
  scope: rg
  params: {
    location: location
    tags: tags
  }
}

output resourceGroupName string = rg.name
output workspaceId string = monitoring.outputs.workspaceId
output firewallPrivateIp string = deployFirewall ? firewall!.outputs.firewallPrivateIp : ''
output vaultId string = bcdr.outputs.vaultId
output policyAssignmentId string = policyAssign.outputs.policyAssignmentId
