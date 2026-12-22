# One-time setup: Azure + GitHub OIDC

Run everything in one Azure Cloud Shell (Bash) session, because later steps reuse the variables.
The pipeline logs in with OpenID Connect, so no passwords or client secrets are stored in GitHub.

## 1. Budget alert (do this first)

Portal: Cost Management + Billing > Budgets. For example 10 EUR per month with alerts at 50 %, 80 % and 100 %.
A budget only sends e-mails. It does not stop spending.

## 2. Region, resource providers and resource group

Azure for Students subscriptions allow only a few regions, and the list differs per subscription. Check it first:

```bash
az account show --query "{name:name, state:state}" -o table
az policy assignment list --query "[?name=='sys.regionrestriction'].parameters" -o json
```

Use a region from that list. An empty result means that no such restriction was found.

```bash
LOCATION=<REGION>
SUB_ID=$(az account show --query id -o tsv)

# The pipeline has rights on one resource group only, so it cannot register providers itself.
for p in Microsoft.Network Microsoft.Storage Microsoft.OperationalInsights Microsoft.Insights; do
  az provider register --namespace $p --wait
done

az group create --name rg-iac-lab-dev --location $LOCATION
```

## 3. App registration with two federated credentials

Repositories created after 15 July 2026 use an OIDC subject that contains the numeric owner and repository IDs:
`repo:<owner>@<owner_id>/<repo>@<repo_id>:...`. The older format without IDs does not match for them.

```bash
GITHUB_USER=<GITHUB_USER>

# Works for a public repository. For a private one run `gh auth login` first and use:
# REPO_JSON=$(gh api repos/$GITHUB_USER/azure-iac-lab)
REPO_JSON=$(curl -s https://api.github.com/repos/$GITHUB_USER/azure-iac-lab)
PREFIX=$(echo "$REPO_JSON" | jq -r '"repo:\(.owner.login)@\(.owner.id)/\(.name)@\(.id)"')
echo "$PREFIX"   # must contain two numbers, not "null"
```

```bash
APP_ID=$(az ad app create --display-name gh-iac-lab --query appId -o tsv)
SP_ID=$(az ad sp create --id $APP_ID --query id -o tsv)

add_credential() {
  jq -n --arg name "$1" --arg subject "$2" '{name: $name, subject: $subject,
    issuer: "https://token.actions.githubusercontent.com",
    audiences: ["api://AzureADTokenExchange"]}' > credential.json
  az ad app federated-credential create --id $APP_ID --parameters @credential.json
}

add_credential github-pr      "$PREFIX:pull_request"      # what-if job
add_credential github-env-dev "$PREFIX:environment:dev"   # deploy job
```

There is no credential for `ref:refs/heads/main`: the deploy job uses the environment `dev`, so its subject is
`environment:dev`, and no other job logs in from `main`.

## 4. Least-privilege role assignment

Rights on the lab resource group only, not on the whole subscription:

```bash
az role assignment create \
  --assignee-object-id $SP_ID \
  --assignee-principal-type ServicePrincipal \
  --role Contributor \
  --scope /subscriptions/$SUB_ID/resourceGroups/rg-iac-lab-dev
```

## 5. GitHub secrets and environment

```bash
echo "AZURE_CLIENT_ID=$APP_ID"
echo "AZURE_TENANT_ID=$(az account show --query tenantId -o tsv)"
echo "AZURE_SUBSCRIPTION_ID=$SUB_ID"
```

Settings > Secrets and variables > Actions > New repository secret: add these three, and `ALERT_EMAIL` with the
address that receives the alert. The first three are identifiers, not credentials.

Settings > Environments > `dev` (create it if it is missing): under Deployment branches and tags allow only `main`.
Without this rule a workflow on any branch could use the `dev` environment and its login.

## 6. Run it

1. Open a pull request: `validate` and `what-if` run, nothing is deployed.
2. Merge it: `validate` and `deploy` run.

## 7. Test the alert

A new alert rule can take a few minutes to become active. Then change an NSG rule by hand and wait for the e-mail:

```bash
az network nsg rule create -g rg-iac-lab-dev --nsg-name nsg-app-dev --name Test-Alert \
  --priority 200 --direction Inbound --access Deny --protocol Tcp --destination-port-ranges 8080
az network nsg rule delete -g rg-iac-lab-dev --nsg-name nsg-app-dev --name Test-Alert
```

## 8. Tear down

```bash
az group delete --name rg-iac-lab-dev --yes --no-wait
az ad app delete --id $APP_ID
```
