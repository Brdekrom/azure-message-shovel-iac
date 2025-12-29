param subscriptionIds object

// SB namespaces + keys (zoals je al had)
var logicAppSiteName string = 'ms'
var sourceRgName string = '<YOUR-SOURCE-RG-NAME>'
var sourceSbnsName string = '<YOUR-SOURCE-SBNS-NAME>'
var targetRgName string = '<YOUR-TARGET-RG-NAME>'
var targetSbnsName string = '<YOUR-TARGET-SBNS-NAME>'


var queuePairs = loadJsonContent('./pairs/queuepairs.json')
var queueWorkflow = loadJsonContent('./workflows/queue-workflow.json')

var topicPairs = loadJsonContent('./pairs/topicpairs.json')
var topicWorkflow = loadJsonContent('./workflows/topic-workflow.json')

var location = resourceGroup().location

// existing namespaces
resource sourceSbns 'Microsoft.ServiceBus/namespaces@2024-01-01' existing = {
  scope: resourceGroup(subscriptionIds.sourceExample, sourceRgName)
  name: sourceSbnsName
}
resource targetSbns 'Microsoft.ServiceBus/namespaces@2024-01-01' existing = {
  scope: resourceGroup(subscriptionIds.targetExample, targetRgName)
  name: targetSbnsName
}
var sourceRootManageSharedAccessKeys = listKeys('${sourceSbns.id}/AuthorizationRules/RootManageSharedAccessKey', '2024-01-01')
var targetRootManageSharedAccessKeys = listKeys('${targetSbns.id}/AuthorizationRules/RootManageSharedAccessKey', '2024-01-01')

resource sourceSbnsConnector 'Microsoft.Web/connections@2016-06-01' = {
  name: '<INSERT-SOURCE-NAME>'
  location: location
  properties: {
    displayName: '<INSERT-NAME>'
    api: {
      id: subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'servicebus')
    }
    parameterValues: {
      connectionString: sourceRootManageSharedAccessKeys.primaryConnectionString
    }
  }
}

resource targetSbnsConnector 'Microsoft.Web/connections@2016-06-01' = {
  name: '<INSERT-TARGET-NAME>'
  location: location
  properties: {
    displayName: '<INSERT-TARGET-NAME>'
    api: {
      id: subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'servicebus')
    }
    parameterValues: {
      connectionString: targetRootManageSharedAccessKeys.primaryConnectionString
    }
  }
}


@batchSize(10)
resource queuereplicators 'Microsoft.Logic/workflows@2019-05-01' = [
  for (pair, i) in queuePairs: {
    name: '${logicAppSiteName}-${pair.targetQueue}'
    location: location
    properties: {
      state: 'Enabled'
      definition: queueWorkflow.definition
      parameters: {
        '$connections': {
          value: {
            servicebus_source: {
              connectionId: sourceSbnsConnector.id
              connectionName: sourceSbnsConnector.name
              id: subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'servicebus')
            }
            servicebus_target: {
              connectionId: targetSbnsConnector.id
              connectionName: targetSbnsConnector.name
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

@batchSize(10)
resource topicreplicators 'Microsoft.Logic/workflows@2019-05-01' = [
  for (pair, i) in topicPairs: {
    name: '${logicAppSiteName}-${pair.sourceSubscription}-${pair.targetTopic}'
    location: location
    properties: {
      state: 'Enabled'
      definition: topicWorkflow.definition
      parameters: {
        '$connections': {
          value: {
            servicebus_source: {
              connectionId: sourceSbnsConnector.id
              connectionName: sourceSbnsConnector.name
              id: subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'servicebus')
            }
            servicebus_target: {
              connectionId: targetSbnsConnector.id
              connectionName: targetSbnsConnector.name
              id: subscriptionResourceId('Microsoft.Web/locations/managedApis', location, 'servicebus')
            }
          }
        }
        SourceTopic: { value: pair.sourceTopic}
        SourceSubscription: { value: pair.sourceSubscription }
        TargetTopic: { value: pair.targetTopic }
      }
    }
  }
]

