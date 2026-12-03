@description('Azure region.')
param location string

@description('Globally unique Key Vault name (3-24 chars).')
param keyVaultName string

@description('Subnet ID that is allowed to reach the vault.')
param allowedSubnetId string

@description('Name of the secret to create.')
param secretName string = 'api-key'

@secure()
@description('Value of the secret. Never hard-code this; pass it in at deploy time.')
param secretValue string

resource vault 'Microsoft.KeyVault/vaults@2024-11-01' = {
  name: keyVaultName
  location: location
  properties: {
    tenantId: tenant().tenantId
    sku: {
      family: 'A'
      name: 'standard'
    }
    // Permissions come from Azure RBAC role assignments, not legacy access policies.
    enableRbacAuthorization: true
    enableSoftDelete: true
    softDeleteRetentionInDays: 7
    // Once on, it can't be turned off, and deleted vaults can't be purged early.
    enablePurgeProtection: true
    // Default deny: only the allowed subnet (and trusted Azure services) get in.
    networkAcls: {
      defaultAction: 'Deny'
      bypass: 'AzureServices'
      virtualNetworkRules: [
        {
          id: allowedSubnetId
        }
      ]
    }
  }
}

// Creating a secret through ARM is a control-plane call, so it works even though
// the vault firewall blocks data-plane calls from your laptop.
resource secret 'Microsoft.KeyVault/vaults/secrets@2024-11-01' = {
  parent: vault
  name: secretName
  properties: {
    value: secretValue
  }
}

output keyVaultName string = vault.name
output vaultUri string = vault.properties.vaultUri
output secretName string = secret.name