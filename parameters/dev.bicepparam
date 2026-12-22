using '../main.bicep'

param environment = 'dev'
// Set ALERT_EMAIL in the shell or as a GitHub secret, so the address is not in the repository.
param alertEmail = readEnvironmentVariable('ALERT_EMAIL')
param logRetentionDays = 30
