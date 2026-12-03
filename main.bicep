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

var prefix = '${workload}-${environment}'

@secure()
@description('Value stored in Key Vault as the api-key secret.')
param apiKeyValue string

var suffix = uniqueString(resourceGroup().id)
var keyVaultName = take('kv-${workload}-${suffix}', 24)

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