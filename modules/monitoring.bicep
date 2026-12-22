// Log Analytics workspace, NSG diagnostic settings and an Activity Log alert
// that fires when an NSG or one of its rules is created, changed or deleted.
// Both operation levels are needed: the portal edits a single rule (securityRules/write),
// while Bicep, ARM and some CLI calls write the whole NSG (networkSecurityGroups/write).

param environment string
param location string
param workspaceName string
param alertEmail string
param logRetentionDays int
param nsgNames array
param tags object

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: workspaceName
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: logRetentionDays
  }
}

// Reference the NSGs created by the network module (same resource group).
resource nsgs 'Microsoft.Network/networkSecurityGroups@2023-11-01' existing = [for name in nsgNames: {
  name: name
}]

resource nsgDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = [for (name, i) in nsgNames: {
  name: 'diag-${name}'
  scope: nsgs[i]
  properties: {
    workspaceId: workspace.id
    logs: [
      {
        categoryGroup: 'allLogs'
        enabled: true
      }
    ]
  }
}]

resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'ag-secops-${environment}'
  location: 'global'
  tags: tags
  properties: {
    groupShortName: 'secops'
    enabled: true
    emailReceivers: [
      {
        name: 'owner'
        emailAddress: alertEmail
        useCommonAlertSchema: true
      }
    ]
  }
}

resource nsgRuleChangeAlert 'Microsoft.Insights/activityLogAlerts@2020-10-01' = {
  name: 'alert-nsg-rule-change-${environment}'
  location: 'global'
  tags: tags
  properties: {
    description: 'Fires when an NSG or an NSG security rule is written or deleted in this resource group.'
    enabled: true
    scopes: [
      resourceGroup().id
    ]
    condition: {
      allOf: [
        {
          field: 'category'
          equals: 'Administrative'
        }
        {
          field: 'status'
          equals: 'Succeeded'
        }
        {
          anyOf: [
            {
              field: 'operationName'
              equals: 'Microsoft.Network/networkSecurityGroups/write'
            }
            {
              field: 'operationName'
              equals: 'Microsoft.Network/networkSecurityGroups/delete'
            }
            {
              field: 'operationName'
              equals: 'Microsoft.Network/networkSecurityGroups/securityRules/write'
            }
            {
              field: 'operationName'
              equals: 'Microsoft.Network/networkSecurityGroups/securityRules/delete'
            }
          ]
        }
      ]
    }
    actions: {
      actionGroups: [
        {
          actionGroupId: actionGroup.id
        }
      ]
    }
  }
}

output workspaceId string = workspace.id
