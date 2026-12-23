targetScope = 'subscription'

@description('Custom policy definition blocking Public IP attachment to NICs.')
resource denyNicPublicIp 'Microsoft.Authorization/policyDefinitions@2023-04-01' = {
  name: 'deny-nic-public-ip'
  properties: {
    displayName: 'Enforce Private-Only: Deny Public IPs on NICs'
    description: 'Prevents attachment of Public IP addresses to NICs in alignment with Hub-Spoke Landing Zone guardrails.'
    policyType: 'Custom'
    mode: 'All'
    policyRule: {
      if: {
        allOf: [
          {
            field: 'type'
            equals: 'Microsoft.Network/networkInterfaces'
          }
          {
            not: {
              field: 'Microsoft.Network/networkInterfaces/ipConfigurations[*].publicIpAddress.id'
              exists: 'false'
            }
          }
        ]
      }
      then: {
        effect: 'deny'
      }
    }
  }
}

output policyDefinitionId string = denyNicPublicIp.id
