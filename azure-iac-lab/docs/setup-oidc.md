# One-time setup: Azure + GitHub OIDC

Run these in Azure Cloud Shell (bash) or a local terminal with the Azure CLI. Replace the placeholders.
The pipeline logs in with OpenID Connect, so no passwords or client secrets are stored in GitHub.

## 1. Resource group and budget alert (do this first)

```bash
az login
az account set --subscription "<SUBSCRIPTION_ID>"
az group create --name rg-iac-lab-dev --location westeurope
```

Create a monthly budget with an e-mail alert (Portal: Cost Management + Billing > Budgets), e.g. 10 EUR with
alerts at 50 %, 80 % and 100 %. Do this before deploying anything.

## 2. App registration with a federated credential

```bash
APP_NAME=gh-iac-lab
az ad app create --display-name $APP_NAME
APP_ID=$(az ad app list --display-name $APP_NAME --query "[0].appId" -o tsv)
az ad sp create --id $APP_ID

# Allow the main branch of your repo to log in
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "github-main",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:<GITHUB_USER>/azure-iac-lab:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Allow pull requests (for the what-if job)
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "github-pr",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:<GITHUB_USER>/azure-iac-lab:pull_request",
  "audiences": ["api://AzureADTokenExchange"]
}'
```

The `deploy` job uses a GitHub environment named `dev`. If you want the login to work for that job, add a third
federated credential with subject `repo:<GITHUB_USER>/azure-iac-lab:environment:dev`.

## 3. Least-privilege role assignment

Give the app rights on the lab resource group only, not on the whole subscription:

```bash
SUB_ID=$(az account show --query id -o tsv)
az role assignment create \
  --assignee $APP_ID \
  --role Contributor \
  --scope /subscriptions/$SUB_ID/resourceGroups/rg-iac-lab-dev
```

## 4. GitHub repository secrets

Settings > Secrets and variables > Actions:

| Secret | Value |
| --- | --- |
| `AZURE_CLIENT_ID` | `$APP_ID` |
| `AZURE_TENANT_ID` | output of `az account show --query tenantId -o tsv` |
| `AZURE_SUBSCRIPTION_ID` | `$SUB_ID` |

These are identifiers, not credentials, but keep them as secrets anyway.

## 5. First deployment from your machine (optional sanity check)

```bash
az deployment group what-if -g rg-iac-lab-dev -f main.bicep -p parameters/dev.bicepparam
az deployment group create  -g rg-iac-lab-dev -f main.bicep -p parameters/dev.bicepparam
```

## 6. Tear down

```bash
az group delete --name rg-iac-lab-dev --yes --no-wait
```
