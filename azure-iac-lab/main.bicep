// Entry point: deploys a small, secure-by-default Azure baseline into one resource group.
// Scope: resource group. Deploy with:
//   az deployment group create -g <rg> -f main.bicep -p parameters/dev.bicepparam

targetScope = 'resourceGroup'

@description('Short environment name used in resource names (e.g. dev).')
param environment string = 'dev'

@description('Azure region. Defaults to the resource group location.')
param location string = resourceGroup().location

@description('Address space of the virtual network.')
param vnetAddressPrefix string = '10.10.0.0/16'

@description('Address prefix of the application subnet.')
param appSubnetPrefix string = '10.10.1.0/24'

@description('Address prefix of the data subnet.')
param dataSubnetPrefix string = '10.10.2.0/24'

@description('E-mail address that receives the NSG-change alert.')
param alertEmail string

@description('Log Analytics retention in days.')
@minValue(30)
@maxValue(730)
param logRetentionDays int = 30

var tags = {
  project: 'azure-iac-lab'
  environment: environment
  purpose: 'learning-lab'
}

module network 'modules/network.bicep' = {
  name: 'network'
  params: {
    environment: environment
    location: location
    vnetAddressPrefix: vnetAddressPrefix
    appSubnetPrefix: appSubnetPrefix
    dataSubnetPrefix: dataSubnetPrefix
    tags: tags
  }
}

module monitoring 'modules/monitoring.bicep' = {
  name: 'monitoring'
  params: {
    environment: environment
    location: location
    alertEmail: alertEmail
    logRetentionDays: logRetentionDays
    nsgNames: network.outputs.nsgNames
    tags: tags
  }
}

module storage 'modules/storage.bicep' = {
  name: 'storage'
  params: {
    environment: environment
    location: location
    workspaceId: monitoring.outputs.workspaceId
    tags: tags
  }
}

output vnetId string = network.outputs.vnetId
output workspaceId string = monitoring.outputs.workspaceId
output storageAccountName string = storage.outputs.storageAccountName
