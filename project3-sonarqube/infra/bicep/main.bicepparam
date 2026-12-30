using './main.bicep'

// Change this to something unique, e.g. sonar-<your initials>-<random number>
param dnsLabel = 'sonar-az400-lab-1234'

// Read the DB password from an environment variable so it never lands in Git:
//   export SONAR_DB_PASSWORD='<a strong password>'
param dbPassword = readEnvironmentVariable('SONAR_DB_PASSWORD')
