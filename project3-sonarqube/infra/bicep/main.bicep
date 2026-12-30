// Project 3 - SonarQube on Azure Container Instances (lab grade, not production)
// One container group with two containers that share localhost:
//   - sonarqube : the SonarQube Community Build web/compute/search engine on port 9000
//   - postgres  : its database (ephemeral: data is lost when the group restarts)
targetScope = 'resourceGroup'

@description('Azure region. Defaults to the resource group location.')
param location string = resourceGroup().location

@description('Globally unique DNS label. SonarQube will be at http://<label>.<region>.azurecontainer.io:9000')
@minLength(3)
@maxLength(60)
param dnsLabel string

@description('SonarQube image tag. "community" is the free Community Build.')
param sonarImage string = 'sonarqube:community'

@description('Password for the internal Postgres user. Only reachable on localhost inside the group.')
@secure()
param dbPassword string

@description('Common tags')
param tags object = {
  project: 'az400-project3'
  purpose: 'sonarqube-lab'
}

var dbUser = 'sonar'
var dbName = 'sonarqube'

resource sonar 'Microsoft.ContainerInstance/containerGroups@2023-05-01' = {
  name: 'cg-sonarqube-${dnsLabel}'
  location: location
  tags: tags
  properties: {
    osType: 'Linux'
    restartPolicy: 'OnFailure'
    ipAddress: {
      type: 'Public'
      dnsNameLabel: dnsLabel
      ports: [
        {
          protocol: 'TCP'
          port: 9000
        }
      ]
    }
    containers: [
      {
        name: 'postgres'
        properties: {
          image: 'postgres:16-alpine'
          resources: {
            requests: {
              cpu: 1
              memoryInGB: 1
            }
          }
          environmentVariables: [
            { name: 'POSTGRES_USER', value: dbUser }
            { name: 'POSTGRES_DB', value: dbName }
            { name: 'POSTGRES_PASSWORD', secureValue: dbPassword }
          ]
          ports: [
            { protocol: 'TCP', port: 5432 }
          ]
        }
      }
      {
        name: 'sonarqube'
        properties: {
          image: sonarImage
          resources: {
            requests: {
              cpu: 2
              memoryInGB: 4
            }
          }
          environmentVariables: [
            { name: 'SONAR_JDBC_URL', value: 'jdbc:postgresql://localhost:5432/${dbName}' }
            { name: 'SONAR_JDBC_USERNAME', value: dbUser }
            { name: 'SONAR_JDBC_PASSWORD', secureValue: dbPassword }
            // ACI cannot raise vm.max_map_count, so skip Elasticsearch bootstrap checks (lab only)
            { name: 'SONAR_ES_BOOTSTRAP_CHECKS_DISABLE', value: 'true' }
          ]
          ports: [
            { protocol: 'TCP', port: 9000 }
          ]
          livenessProbe: {
            httpGet: {
              path: '/api/system/status'
              port: 9000
            }
            initialDelaySeconds: 240
            periodSeconds: 30
            failureThreshold: 10
          }
        }
      }
    ]
  }
}

output sonarUrl string = 'http://${sonar.properties.ipAddress.fqdn}:9000'
output containerGroupName string = sonar.name
