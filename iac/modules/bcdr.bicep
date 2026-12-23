@description('Azure region for the Recovery Services Vault.')
param location string

@description('Name of the Recovery Services Vault.')
param vaultName string = 'rsv-hybrid-bcdr'

@description('Resource tags applied to the Recovery Services Vault.')
param tags object = {}

resource rsv 'Microsoft.RecoveryServices/vaults@2024-04-01' = {
  name: vaultName
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicNetworkAccess: 'Enabled'
    redundancySettings: {
      standardTierStorageRedundancy: 'LocallyRedundant'
      crossRegionRestore: 'Disabled'
    }
    securitySettings: {
      softDeleteSettings: {
        softDeleteState: 'AlwaysON'
        softDeleteRetentionPeriodInDays: 14
        enhancedSecurityState: 'AlwaysON'
      }
    }
    restoreSettings: {
      crossSubscriptionRestoreSettings: {
        crossSubscriptionRestoreState: 'Enabled'
      }
    }
  }
}

output vaultId string = rsv.id
output vaultName string = rsv.name
