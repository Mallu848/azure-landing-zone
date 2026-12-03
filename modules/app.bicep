@description('Azure region.')
param location string

@description('Short prefix used to name resources.')
param prefix string

@description('Globally unique web app name.')
param appName string

@description('App Service plan SKU. VNet integration needs Basic (B1) or higher.')
param skuName string = 'B1'

@description('Linux runtime stack.')
param linuxFxVersion string = 'NODE|22-lts'

@description('Subnet used for regional VNet integration.')
param integrationSubnetId string

@description('Name of the Key Vault holding the secret.')
param keyVaultName string

@description('URI of the Key Vault, ending in a slash.')
param vaultUri string

@description('Name of the secret the app reads.')
param secretName string

var keyVaultSecretsUserRoleId = '4633458b-17de-408a-b874-0445c86b69e6'

resource plan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: 'asp-${prefix}'
  location: location
  kind: 'linux'
  sku: {
    name: skuName
  }
  properties: {
    reserved: true // required for Linux plans
  }
}

resource site 'Microsoft.Web/sites@2024-04-01' = {
  name: appName
  location: location
  kind: 'app,linux'
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    virtualNetworkSubnetId: integrationSubnetId
    vnetRouteAllEnabled: true // send ALL outbound traffic through the VNet, incl. Key Vault lookups
    siteConfig: {
      linuxFxVersion: linuxFxVersion
      minTlsVersion: '1.2'
      ftpsState: 'Disabled'
      appSettings: [
        {
          name: 'API_KEY'
          // A Key Vault reference: App Service fetches the value with its managed identity.
          // No version in the URI means it always picks up the latest version.
          value: '@Microsoft.KeyVault(SecretUri=${vaultUri}secrets/${secretName}/)'
        }
      ]
    }
  }
}

resource vault 'Microsoft.KeyVault/vaults@2024-11-01' existing = {
  name: keyVaultName
}

// Give the app's identity read-only access to secrets, scoped to just this vault.
resource secretsUser 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(vault.id, site.id, keyVaultSecretsUserRoleId)
  scope: vault
  properties: {
    principalId: site.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', keyVaultSecretsUserRoleId)
  }
}

output appName string = site.name
output defaultHostName string = site.properties.defaultHostName
output principalId string = site.identity.principalId