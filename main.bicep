targetScope = 'resourceGroup'

@description('Azure region. If you hit a quota error, try another region.')
param location string = resourceGroup().location

@description('Short workload name used in resource names.')
@minLength(3)
@maxLength(10)
param workload string = 'lzone'

@description('Environment name.')
@allowed([
  'dev'
  'prod'
])
param environment string = 'dev'

@secure()
@description('Value stored in Key Vault as the api-key secret.')
param apiKeyValue string

var prefix = '${workload}-${environment}'
var suffix = uniqueString(resourceGroup().id)
var keyVaultName = take('kv-${workload}-${suffix}', 24)
var appName = 'app-${prefix}-${suffix}'

module network 'modules/network.bicep' = {
  name: 'network'
  params: {
    location: location
    prefix: prefix
  }
}

module keyVault 'modules/keyvault.bicep' = {
  name: 'keyvault'
  params: {
    location: location
    keyVaultName: keyVaultName
    allowedSubnetId: network.outputs.appSubnetId
    secretValue: apiKeyValue
  }
}

module app 'modules/app.bicep' = {
  name: 'app'
  params: {
    location: location
    prefix: prefix
    appName: appName
    integrationSubnetId: network.outputs.appSubnetId
    keyVaultName: keyVault.outputs.keyVaultName
    vaultUri: keyVault.outputs.vaultUri
    secretName: keyVault.outputs.secretName
  }
}

output webAppUrl string = 'https://${app.outputs.defaultHostName}'
output keyVaultName string = keyVault.outputs.keyVaultName
output webAppName string = app.outputs.appName