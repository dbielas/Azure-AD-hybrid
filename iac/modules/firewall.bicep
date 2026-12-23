@description('Azure region for the Hub firewall.')
param location string

@description('Resource ID of AzureFirewallSubnet in Hub-VNet.')
param firewallSubnetId string

@description('Resource ID of the Log Analytics workspace for Firewall insights and diagnostics.')
param workspaceId string

@description('On-premises Active Directory subnet CIDR.')
param onPremAddressPrefix string = '10.0.2.0/24'

@description('Resource tags applied to all firewall resources.')
param tags object = {}

resource pipAzfwHub 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: 'pip-azfw-hub'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
    tier: 'Regional'
  }
  zones: [
    '1'
    '2'
    '3'
  ]
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource fwPolicy 'Microsoft.Network/firewallPolicies@2024-05-01' = {
  name: 'AzFW-Policy-Hub'
  location: location
  tags: tags
  properties: {
    sku: {
      tier: 'Standard'
    }
    threatIntelMode: 'Alert'
    insights: {
      isEnabled: true
      retentionDays: 30
      logAnalyticsResources: {
        defaultWorkspaceId: {
          id: workspaceId
        }
      }
    }
  }
}

resource netRuleGroup 'Microsoft.Network/firewallPolicies/ruleCollectionGroups@2024-05-01' = {
  parent: fwPolicy
  name: 'DefaultNetworkRuleCollectionGroup'
  properties: {
    priority: 200
    ruleCollections: [
      {
        name: 'RC-Core-Infrastructure'
        priority: 200
        ruleCollectionType: 'FirewallPolicyFilterRuleCollection'
        action: {
          type: 'Allow'
        }
        rules: [
          {
            name: 'Allow-Internal-Ping'
            ruleType: 'NetworkRule'
            ipProtocols: [
              'ICMP'
            ]
            sourceAddresses: [
              '10.1.0.0/16'
              '10.2.0.0/16'
              onPremAddressPrefix
            ]
            destinationAddresses: [
              '10.1.0.0/16'
              '10.2.0.0/16'
              onPremAddressPrefix
            ]
            destinationPorts: [
              '*'
            ]
          }
        ]
      }
      {
        name: 'RC-Active-Directory-Sync'
        priority: 202
        ruleCollectionType: 'FirewallPolicyFilterRuleCollection'
        action: {
          type: 'Allow'
        }
        rules: [
          {
            name: 'Allow-AD-Core'
            ruleType: 'NetworkRule'
            ipProtocols: [
              'TCP'
              'UDP'
            ]
            sourceAddresses: [
              '10.1.0.0/16'
              '10.2.0.0/16'
            ]
            destinationAddresses: [
              onPremAddressPrefix
            ]
            destinationPorts: [
              '53'
              '88'
              '135'
              '389'
              '445'
              '636'
            ]
          }
        ]
      }
      {
        name: 'RC-Management'
        priority: 205
        ruleCollectionType: 'FirewallPolicyFilterRuleCollection'
        action: {
          type: 'Allow'
        }
        rules: [
          {
            name: 'Allow-OnPrem-SSH'
            ruleType: 'NetworkRule'
            ipProtocols: [
              'TCP'
            ]
            sourceAddresses: [
              onPremAddressPrefix
            ]
            destinationAddresses: [
              '10.2.0.0/16'
            ]
            destinationPorts: [
              '22'
            ]
          }
        ]
      }
    ]
  }
}

resource appRuleGroup 'Microsoft.Network/firewallPolicies/ruleCollectionGroups@2024-05-01' = {
  parent: fwPolicy
  name: 'DefaultApplicationRuleCollectionGroup'
  dependsOn: [
    netRuleGroup
  ]
  properties: {
    priority: 300
    ruleCollections: [
      {
        name: 'RC-Web-Filtering'
        priority: 300
        ruleCollectionType: 'FirewallPolicyFilterRuleCollection'
        action: {
          type: 'Allow'
        }
        rules: [
          {
            name: 'Allow-Web'
            ruleType: 'ApplicationRule'
            sourceAddresses: [
              '10.2.0.0/24'
            ]
            protocols: [
              {
                protocolType: 'Http'
                port: 80
              }
              {
                protocolType: 'Https'
                port: 443
              }
            ]
            targetFqdns: [
              '*.microsoft.com'
              '*.ubuntu.com'
              '*.github.com'
              '*.google.com'
              'google.com'
            ]
          }
        ]
      }
    ]
  }
}

resource azfw 'Microsoft.Network/azureFirewalls@2024-05-01' = {
  name: 'AzFW-Hub'
  location: location
  tags: tags
  dependsOn: [
    appRuleGroup
  ]
  properties: {
    sku: {
      name: 'AZFW_VNet'
      tier: 'Standard'
    }
    threatIntelMode: 'Alert'
    firewallPolicy: {
      id: fwPolicy.id
    }
    ipConfigurations: [
      {
        name: 'azfw-ipconfig'
        properties: {
          subnet: {
            id: firewallSubnetId
          }
          publicIPAddress: {
            id: pipAzfwHub.id
          }
        }
      }
    ]
  }
}

resource azfwDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'diag-azfw-to-sentinel'
  scope: azfw
  properties: {
    workspaceId: workspaceId
    logs: [
      {
        category: 'AzureFirewallApplicationRule'
        enabled: true
      }
      {
        category: 'AzureFirewallNetworkRule'
        enabled: true
      }
      {
        category: 'AzureFirewallDnsProxy'
        enabled: true
      }
    ]
  }
}

output firewallId string = azfw.id
output firewallPrivateIp string = azfw.properties.ipConfigurations[0].properties.privateIPAddress
