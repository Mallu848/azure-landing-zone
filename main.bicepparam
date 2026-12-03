using './main.bicep'

param workload = 'lzone'
param environment = 'dev'
param apiKeyValue = readEnvironmentVariable('API_KEY_VALUE')