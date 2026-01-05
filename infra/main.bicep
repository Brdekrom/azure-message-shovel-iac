param subscriptionIds object

param location string = resourceGroup().location

// Naming
var logicAppSiteName = 'ms' // jouw bestaande
var planName = '${logicAppSiteName}-la-plan'
var storageName = toLower(replace('${logicAppSiteName}lastg${uniqueString(resourceGroup().id)}', '-', ''))

// SB namespaces (zoals je al had)
var xadpRgName = 'xadp-o'
var xadpNamespaceName = 'apead-sbns'

var azcoreRgName = 'azcore'
var azcoreNamespaceName = 'azcorebus'

// existing namespaces
resource xadpSb 'Microsoft.ServiceBus/namespaces@2024-01-01' existing = {
  scope: resourceGroup(subscriptionIds.xadp, xadpRgName)
  name: xadpNamespaceName
}

resource azcoreSb 'Microsoft.ServiceBus/namespaces@2024-01-01' existing = {
  scope: resourceGroup(subscriptionIds.azcore, azcoreRgName)
  name: azcoreNamespaceName
}

var xadpKeys = listKeys('${xadpSb.id}/AuthorizationRules/RootManageSharedAccessKey', '2024-01-01')
var azcoreKeys = listKeys('${azcoreSb.id}/AuthorizationRules/RootManageSharedAccessKey', '2024-01-01')

// Storage voor Logic Apps Standard (required)
resource stg 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageName
  location: location
  sku: { name: 'Standard_LRS' }
  kind: 'StorageV2'
  properties: {
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
  }
}

var stgKey = stg.listKeys().keys[0].value
var stgConn = 'DefaultEndpointsProtocol=https;AccountName=${stg.name};AccountKey=${stgKey};EndpointSuffix=${environment().suffixes.storage}'

// Workflow Standard plan (WS1)
resource plan 'Microsoft.Web/serverfarms@2023-12-01' = {
  name: planName
  location: location
  sku: {
    name: 'WS1'
    tier: 'WorkflowStandard'
  }
  kind: 'workflowStandard'
}

// 1 Logic App Standard host (workflowapp)
resource logicApp 'Microsoft.Web/sites@2023-12-01' = {
  name: logicAppSiteName
  location: location
  kind: 'workflowapp'
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    siteConfig: {
      appSettings: [
        // required
        { name: 'AzureWebJobsStorage', value: stgConn }
        { name: 'FUNCTIONS_EXTENSION_VERSION', value: '~4' }
        { name: 'FUNCTIONS_WORKER_RUNTIME', value: 'node' }  // keep as-is for Logic Apps runtime
        { name: 'WORKFLOWS_EXTENSION_VERSION', value: '~1' }

        // deploy model (zip)
        { name: 'WEBSITE_RUN_FROM_PACKAGE', value: '1' }
        // Jouw “shovel” config: connection strings naar beide namespaces
        // (workflows gebruiken deze via parameters/appsettings)
        { name: 'ServiceBus__Source__ConnectionString', value: xadpKeys.primaryConnectionString }
        { name: 'ServiceBus__Target__ConnectionString', value: azcoreKeys.primaryConnectionString }

        // Optioneel: globale tuning
        { name: 'Workflows__BatchSize', value: '10' }
      ]
    }
  }
}

output logicAppName string = logicApp.name
output logicAppHostName string = logicApp.properties.defaultHostName
