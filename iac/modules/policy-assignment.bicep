@description('Resource ID of the custom deny-nic-public-ip policy definition.')
param policyDefinitionId string

resource denyPublicIpAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'enforce-private-only-nics'
  properties: {
    displayName: 'Enforce Private-Only: Deny Public IPs on NICs'
    description: 'Blocks public IP attachment on workload NICs inside the hybrid landing zone resource group.'
    enforcementMode: 'Default'
    policyDefinitionId: policyDefinitionId
  }
}

output policyAssignmentId string = denyPublicIpAssignment.id
