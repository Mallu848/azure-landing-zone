@description('Azure region for all network resources.')
param location string

@description('Short prefix used to name resources.')
param prefix string

@description('Address space for the whole virtual network.')
param vnetAddressPrefix string = '10.50.0.0/16'

@description('Subnet for the web app (VNet integration). Must be empty and delegated.')
param appSubnetPrefix string = '10.50.1.0/24'

@description('Subnet reserved for data-tier resources.')
param dataSubnetPrefix string = '10.50.2.0/24'

// NSG for the app subnet: this controls OUTBOUND traffic from the integrated web app.
resource appNsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-${prefix}-app'
  location: location
  properties: {
    securityRules: [
      {
        name: 'Allow-HTTPS-Out-To-Internet'
        properties: {
          priority: 100
          direction: 'Outbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: 'Internet'
          destinationPortRange: '443'
        }
      }
      {
        name: 'Allow-HTTPS-Out-To-VNet'
        properties: {
          priority: 110
          direction: 'Outbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: 'VirtualNetwork'
          destinationPortRange: '443'
        }
      }
    ]
  }
}

// NSG for the data subnet: only the app subnet may talk to it.
resource dataNsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-${prefix}-data'
  location: location
  properties: {
    securityRules: [
      {
        name: 'Allow-HTTPS-From-AppSubnet'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: appSubnetPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: dataSubnetPrefix
          destinationPortRange: '443'
        }
      }
      {
        // Azure's built-in AllowVnetInBound rule (priority 65000) would otherwise let
        // every subnet in the VNet in. An explicit deny at a lower number wins.
        name: 'Deny-All-Other-Inbound'
        properties: {
          priority: 4000
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ]
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-${prefix}'
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [
        vnetAddressPrefix
      ]
    }
    subnets: [
      {
        name: 'snet-app'
        properties: {
          addressPrefix: appSubnetPrefix
          networkSecurityGroup: {
            id: appNsg.id
          }
          // Lets Key Vault accept traffic that originates from this subnet.
          serviceEndpoints: [
            {
              service: 'Microsoft.KeyVault'
            }
          ]
          // Required for App Service regional VNet integration.
          delegations: [
            {
              name: 'delegation-appservice'
              properties: {
                serviceName: 'Microsoft.Web/serverFarms'
              }
            }
          ]
        }
      }
      {
        name: 'snet-data'
        properties: {
          addressPrefix: dataSubnetPrefix
          networkSecurityGroup: {
            id: dataNsg.id
          }
        }
      }
    ]
  }
}

output vnetId string = vnet.id
output appSubnetId string = vnet.properties.subnets[0].id
output dataSubnetId string = vnet.properties.subnets[1].id