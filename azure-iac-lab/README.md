# azure-iac-lab

A small learning lab: a secure-by-default Azure baseline written as Bicep, deployed through GitHub Actions
with OIDC (no stored secrets). It is not production infrastructure. I built it to practise infrastructure as code,
monitoring and a CI/CD pipeline with a security focus.

## What it deploys

```mermaid
flowchart LR
    subgraph RG[Resource group rg-iac-lab-dev]
        subgraph VNET[vnet-dev 10.10.0.0/16]
            APP[snet-app 10.10.1.0/24<br/>nsg-app]
            DATA[snet-data 10.10.2.0/24<br/>nsg-data]
        end
        LAW[(Log Analytics workspace)]
        ST[Storage account<br/>private, TLS 1.2, no shared key]
        AG[Action group e-mail]
        AL[Activity log alert<br/>NSG rule write/delete]
    end
    APP -- 1433 only --> DATA
    VNET -. NSG logs .-> LAW
    ST -. blob audit logs .-> LAW
    AL --> AG
```

| Module | Resources | Security idea |
| --- | --- | --- |
| `modules/network.bicep` | VNet, two subnets, two NSGs | Data subnet accepts SQL (1433) only from the app subnet; explicit deny-all rule |
| `modules/monitoring.bicep` | Log Analytics, NSG diagnostic settings, action group, Activity Log alert | Any change to an NSG rule sends an e-mail |
| `modules/storage.bicep` | Storage account, blob diagnostic setting | HTTPS only, TLS 1.2, no anonymous access, no shared-key access, public network access disabled |

## Pipeline

- Pull request: `az bicep lint`, `az bicep build`, then `az deployment group what-if` (shows the planned changes, deploys nothing).
- Push to `main`: lint, build, deploy to `rg-iac-lab-dev`.
- Login with OpenID Connect to an app registration that has Contributor on the one resource group only.

Setup steps are in [docs/setup-oidc.md](docs/setup-oidc.md).

## Design decisions

- **Bicep over Terraform for this first version:** Azure-native, no state file to manage. A Terraform version of the network module is a possible follow-up for comparison.
- **Secure defaults in code:** the secure settings are part of the template, so a review shows them and `what-if` shows drift.
- **Least privilege for the pipeline:** the app can only touch one resource group, and no secrets are stored.
- **Monitoring from the start:** every resource that supports it sends logs to one workspace.

## Cost and cleanup

Nearly everything here is free or very cheap at lab scale (VNet and NSGs are free; Log Analytics and the storage account cost cents). Set a budget alert first and remove everything when done:

```bash
az group delete --name rg-iac-lab-dev --yes --no-wait
```

## Known limitations

- Single environment and single region; no remote state or multiple stages.
- No private endpoints, so the storage account is not reachable from the VNet in this version.
- No Azure Policy or Defender for Cloud configuration yet.
- Tested in an Azure for Students subscription, not an enterprise landing zone.

## Next steps

- Add Microsoft Sentinel on the workspace and a `detections/` folder with KQL rules mapped to MITRE ATT&CK.
- Add an Azure Policy assignment (for example deny public blob access) through Bicep.
- Port the network module to Terraform.
