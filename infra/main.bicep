param subscriptionIds object
param logicAppSiteName string = 'message-shovel-bicep-result'

// SB namespaces + keys (zoals je al had)
var xadpRgName string = 'xadp-o'
var xadpNamespaceName string = 'apead-sbns'
var azcoreRgName string = 'azcore'
var azcoreNamespaceName string = 'azcorebus'


// Jouw 100 queues uit file
var queuePairs object[] = loadJsonContent('queuepairs.json')
var workflow = loadJsonContent('./workflow.json')
var location = resourceGroup().location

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

resource sbConnXadp 'Microsoft.Web/connections@2016-06-01' = {
  name: 'servicebus-xadp'
  location: location
  properties: {
    displayName: 'sb-xadp'
    api: {
      // Managed API-id voor Service Bus in deze regio (géén preview)
      id: subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'servicebus')
    }
    parameterValues: {
      // Gebruik primaryConnectionString van je bestaande namespace A
      connectionString: xadpKeys.primaryConnectionString
    }
  }
}

resource sbConnAzcore 'Microsoft.Web/connections@2016-06-01' = {
  name: 'servicebus-azcore'
  location: location
  properties: {
    displayName: 'sb-azcore'
    api: {
      id: subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'servicebus')
    }
    parameterValues: {
      // Gebruik primaryConnectionString van je bestaande namespace B
      connectionString: azcoreKeys.primaryConnectionString
    }
  }
}

// Voor elke queuePair maken we 1 workflow (consumption) die messages van A -> B kopieert
// Verwacht 'queuepairs.json' items zoals: [{ "source": "queue-a", "target": "queue-b" }, ...]
@batchSize(10)
resource replicators 'Microsoft.Logic/workflows@2019-05-01' = [
  for (pair, i) in queuePairs: {
    name: '${logicAppSiteName}-${pair.targetQueue}'
    location: location
    properties: {
      state: 'Enabled'
      // Workflow-definitie (Consumption) – geen preview, gebruikt Service Bus managed connector
      definition: workflow.definition
      // Koppelt de twee API-connections aan de workflow
      parameters: {
        '$connections': {
          value: {
            servicebus_source: {
              connectionId: sbConnXadp.id
              connectionName: sbConnXadp.name
              id: subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'servicebus')
            }
            servicebus_target: {
              connectionId: sbConnAzcore.id
              connectionName: sbConnAzcore.name
              id: subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'servicebus')
            }
          }
        }
        SourceQueue: { value: pair.sourceQueue }
        TargetQueue: { value: pair.targetQueue }
      }
    }
  }
]
