@description('Azure region for networking resources.')
param location string

@description('On-premises Active Directory subnet CIDR.')
param onPremAddressPrefix string = '10.0.2.0/24'

@description('On-premises RRAS VPN public IP (use RFC 5737 example IP until deployment).')
param onPremGatewayIp string = '203.0.113.10'

@description('Private IP of the Hub Azure Firewall for UDR next-hop inspection.')
param firewallPrivateIp string = '10.3.1.4'

@description('Deploy the Route-Based S2S VPN Gateway and IPsec connection.')
param deployVpnGateway bool = true

@description('Pre-shared key for the IKEv2 S2S IPsec tunnel. Supply at deployment time via CLI or Key Vault.')
@secure()
param vpnSharedKey string = ''

@description('Resource tags applied to all network resources.')
param tags object = {}

// Least-privilege NSG aligned with ADR-001 (replaces permissive lab rules)
resource nsgSpokeWorkloads 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-spoke-workloads'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'Allow-OnPrem-Hybrid'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: '*'
          sourceAddressPrefix: onPremAddressPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: 'VirtualNetwork'
          destinationPortRanges: [
            '22'
            '53'
            '88'
            '135'
            '389'
            '445'
            '636'
            '3389'
          ]
        }
      }
      {
        name: 'Deny-Internet-Inbound'
        properties: {
          priority: 4096
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: 'Internet'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ]
  }
}

// UDRs preventing asymmetric routing by steering traffic through Azure Firewall
resource rtGatewaySubnet 'Microsoft.Network/routeTables@2024-05-01' = {
  name: 'RT-GatewaySubnet'
  location: location
  tags: tags
  properties: {
    disableBgpRoutePropagation: false
    routes: [
      {
        name: 'prem-to-spoke-2'
        properties: {
          addressPrefix: '10.2.0.0/16'
          nextHopType: 'VirtualAppliance'
          nextHopIpAddress: firewallPrivateIp
        }
      }
    ]
  }
}

resource rtSpoke2 'Microsoft.Network/routeTables@2024-05-01' = {
  name: 'RT-Spoke2'
  location: location
  tags: tags
  properties: {
    disableBgpRoutePropagation: false
    routes: [
      {
        name: 'Default-Route'
        properties: {
          addressPrefix: '0.0.0.0/0'
          nextHopType: 'VirtualAppliance'
          nextHopIpAddress: firewallPrivateIp
        }
      }
      {
        name: 'To-on-prem'
        properties: {
          addressPrefix: onPremAddressPrefix
          nextHopType: 'VirtualAppliance'
          nextHopIpAddress: firewallPrivateIp
        }
      }
      {
        name: 'To-Spoke1'
        properties: {
          addressPrefix: '10.1.0.0/16'
          nextHopType: 'VirtualAppliance'
          nextHopIpAddress: firewallPrivateIp
        }
      }
    ]
  }
}

resource hubVnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'Hub-VNet'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.3.0.0/16'
      ]
    }
    subnets: [
      {
        name: 'AzureFirewallSubnet'
        properties: {
          addressPrefix: '10.3.1.0/26'
          defaultOutboundAccess: false
        }
      }
    ]
  }
}

resource transitVnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vm-testVNET'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.1.0.0/16'
      ]
    }
    subnets: [
      {
        name: 'snet-workloads'
        properties: {
          addressPrefix: '10.1.1.0/24'
          defaultOutboundAccess: false
          networkSecurityGroup: {
            id: nsgSpokeWorkloads.id
          }
        }
      }
      {
        name: 'GatewaySubnet'
        properties: {
          addressPrefix: '10.1.255.0/27'
          routeTable: {
            id: rtGatewaySubnet.id
          }
        }
      }
    ]
  }
}

resource spoke2Vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'Spoke2-VNet'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.2.0.0/16'
      ]
    }
    subnets: [
      {
        name: 'subnet-1'
        properties: {
          addressPrefix: '10.2.0.0/24'
          defaultOutboundAccess: false
          networkSecurityGroup: {
            id: nsgSpokeWorkloads.id
          }
          routeTable: {
            id: rtSpoke2.id
          }
        }
      }
    ]
  }
}

// Bidirectional VNet Peerings
resource peeringHubToTransit 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: hubVnet
  name: 'Hub-to-Transit'
  properties: {
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    allowGatewayTransit: false
    useRemoteGateways: deployVpnGateway
    remoteVirtualNetwork: {
      id: transitVnet.id
    }
  }
  dependsOn: deployVpnGateway ? [vngHybridCore] : []
}

resource peeringTransitToHub 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: transitVnet
  name: 'Transit-to-Hub'
  properties: {
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    allowGatewayTransit: true
    useRemoteGateways: false
    remoteVirtualNetwork: {
      id: hubVnet.id
    }
  }
  dependsOn: deployVpnGateway ? [vngHybridCore] : []
}

resource peeringHubToSpoke2 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: hubVnet
  name: 'Hub-to-Spoke2'
  properties: {
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    allowGatewayTransit: false
    useRemoteGateways: false
    remoteVirtualNetwork: {
      id: spoke2Vnet.id
    }
  }
}

resource peeringSpoke2ToHub 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: spoke2Vnet
  name: 'Spoke2-to-Hub'
  properties: {
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    allowGatewayTransit: false
    useRemoteGateways: false
    remoteVirtualNetwork: {
      id: hubVnet.id
    }
  }
}

resource peeringTransitToSpoke2 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: transitVnet
  name: 'To-Spoke2'
  properties: {
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    allowGatewayTransit: deployVpnGateway
    useRemoteGateways: false
    remoteVirtualNetwork: {
      id: spoke2Vnet.id
    }
  }
  dependsOn: deployVpnGateway ? [vngHybridCore] : []
}

resource peeringSpoke2ToTransit 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: spoke2Vnet
  name: 'To-Spoke1'
  properties: {
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    allowGatewayTransit: false
    useRemoteGateways: deployVpnGateway
    remoteVirtualNetwork: {
      id: transitVnet.id
    }
  }
  dependsOn: deployVpnGateway ? [vngHybridCore] : []
}

// Conditional Route-Based S2S IPsec VPN Gateway & Connection
resource pipVngHybrid 'Microsoft.Network/publicIPAddresses@2024-05-01' = if (deployVpnGateway) {
  name: 'pip-vng-hybrid'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
    tier: 'Regional'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource vngHybridCore 'Microsoft.Network/virtualNetworkGateways@2024-05-01' = if (deployVpnGateway) {
  name: 'vng-hybrid-core'
  location: location
  tags: tags
  properties: {
    gatewayType: 'Vpn'
    vpnType: 'RouteBased'
    vpnGatewayGeneration: 'Generation1'
    enableBgp: false
    activeActive: false
    sku: {
      name: 'VpnGw1AZ'
      tier: 'VpnGw1AZ'
    }
    ipConfigurations: [
      {
        name: 'vnetGatewayConfig0'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          publicIPAddress: {
            id: pipVngHybrid.id
          }
          subnet: {
            id: transitVnet.properties.subnets[1].id
          }
        }
      }
    ]
  }
}

resource lngOnPrem 'Microsoft.Network/localNetworkGateways@2024-05-01' = if (deployVpnGateway) {
  name: 'lng-onprem-datacenter'
  location: location
  tags: tags
  properties: {
    gatewayIpAddress: onPremGatewayIp
    localNetworkAddressSpace: {
      addressPrefixes: [
        onPremAddressPrefix
      ]
    }
  }
}

resource connAzureToOnPrem 'Microsoft.Network/connections@2024-05-01' = if (deployVpnGateway) {
  name: 'conn-azure-to-onprem'
  location: location
  tags: tags
  properties: {
    connectionType: 'IPsec'
    connectionProtocol: 'IKEv2'
    sharedKey: vpnSharedKey
    enableBgp: false
    routingWeight: 10
    virtualNetworkGateway1: {
      id: vngHybridCore.id
      properties: {}
    }
    localNetworkGateway2: {
      id: lngOnPrem.id
      properties: {}
    }
    ipsecPolicies: [
      {
        dhGroup: 'DHGroup14'
        ikeEncryption: 'AES256'
        ikeIntegrity: 'SHA256'
        ipsecEncryption: 'AES256'
        ipsecIntegrity: 'SHA256'
        pfsGroup: 'PFS2048'
        saDataSizeKilobytes: 102400000
        saLifeTimeSeconds: 27000
      }
    ]
  }
}

output hubVnetId string = hubVnet.id
output firewallSubnetId string = hubVnet.properties.subnets[0].id
output transitVnetId string = transitVnet.id
output spoke2VnetId string = spoke2Vnet.id
