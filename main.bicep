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

module network 'modules/network.bicep' = {
  name: 'network'
  params: {
    location: location
    prefix: prefix
  }
}