# Azure Landing Zone with Bicep

[![Deploy landing zone](https://github.com/Mallu848/azure-landing-zone/actions/workflows/deploy.yml/badge.svg)](https://github.com/Mallu848/azure-landing-zone/actions/workflows/deploy.yml)

A secure, repeatable Azure foundation defined entirely as code. One Bicep deployment builds a locked-down network, a Key Vault with no public access, and a web app that reads its secret from the vault over a private path, using a managed identity instead of stored credentials. A GitHub Actions workflow deploys it with OIDC, so no Azure secret is ever saved in GitHub.

## What it deploys

| Layer | Resources |
|-------|-----------|
| Network | Virtual network (`10.50.0.0/16`), app and data subnets, network security groups |
| Secrets | Key Vault with RBAC authorization, soft delete, purge protection, firewall default-deny |
| Compute | App Service plan (B1, Linux) and a Node.js web app with VNet integration |
| Identity | System-assigned managed identity with the **Key Vault Secrets User** role on the vault |

## Architecture

```
                     Internet
                        |
                  [ Web App ]  <-- system-assigned managed identity
                        |
              VNet integration (delegated subnet)
                        |
        +---------------+----------------+
        |        Virtual network         |
        |   app subnet --service endpoint--> Key Vault (public access denied,
        |                                    only the app subnet is allowed)
        +--------------------------------+
```

The app's `API_KEY` setting is a Key Vault reference. App Service resolves it at runtime using the managed identity, so the secret never appears in code, config files or the repo.

## Security decisions

- **No stored credentials.** The app uses a managed identity. GitHub Actions authenticates to Azure with OIDC federation, not a client secret.
- **Least privilege.** The identity gets only *Key Vault Secrets User* (read secrets), scoped to the one vault.
- **Network lockdown.** The Key Vault firewall defaults to Deny and allows only the app subnet through a service endpoint. NSGs add an explicit deny rule (priority 4000) that overrides the default VNet-inbound allow (priority 65000).
- **Recoverable secrets.** Soft delete (7 days) and purge protection protect against accidental or malicious deletion.
- **Safe address space.** `10.50.0.0/16` avoids overlapping the ranges App Service uses internally.
- **Secure parameters.** The secret value is a `@secure()` parameter supplied from an environment variable, never committed.

## Repository layout

```
azure-landing-zone/
├── main.bicep              # Entry point: wires the modules together
├── main.bicepparam         # Parameters (secret read from an environment variable)
├── modules/
│   ├── network.bicep       # VNet, subnets, NSGs
│   ├── keyvault.bicep      # Key Vault, secret, network rules
│   └── app.bicep           # App Service plan, web app, identity, role assignment
├── app/
│   ├── server.js           # Tiny Node app that reports whether the secret resolved
│   └── package.json
├── docs/                   # Screenshots used in this README
└── .github/workflows/
    └── deploy.yml          # Validate + deploy with OIDC
```

## Deploy it yourself

Prerequisites: Azure CLI with Bicep, an Azure subscription, and quota for one B1 App Service instance in your chosen region.

```powershell
az login
$rg = "rg-landingzone-dev"
az group create --name $rg --location centralus

# Demo secret, kept only in this terminal session
$env:API_KEY_VALUE = "demo-key-7f3a9c2e51b84d06"

# Preview, then deploy
az deployment group what-if --resource-group $rg --parameters main.bicepparam
az deployment group create --resource-group $rg --parameters main.bicepparam --name full
```

Deploy the app code:

```powershell
Compress-Archive -Path app\* -DestinationPath app.zip -Force
$app = az webapp list --resource-group $rg --query "[0].name" -o tsv
az webapp deploy --resource-group $rg --name $app --src-path app.zip --type zip
```

## Verify it works

```powershell
Invoke-RestMethod "https://$app.azurewebsites.net"
```

Expected response:

```json
{
  "service": "landing-zone-demo",
  "message": "Secrets come from Key Vault, over a private path.",
  "secret": { "loaded": true, "length": 24 }
}
```

`loaded: true` shows the app read the secret from Key Vault through its managed identity. In the portal, the web app's *Environment variables* page shows the `API_KEY` setting with a green **Key vault** source.

### Screenshots

**Live response: the secret loaded from Key Vault**

![Live response](docs/live-response.png)

**Key Vault reference resolved in the web app settings**

![Key Vault reference resolved](docs/keyvault-reference.png)

**What-if preview before deploying**

![What-if output](docs/what-if-output.png)

**Access control test: removing the role assignment returns `ForbiddenByRbac`**

![Forbidden error test](docs/forbidden-error-test.png)

**Passwordless deployment with GitHub Actions and OIDC**

![GitHub Actions success](docs/actions-success.png)

## CI/CD with GitHub Actions and OIDC

The workflow in `.github/workflows/deploy.yml` runs two jobs, `validate` and then `deploy`. The deploy job signs in to Azure with `azure/login`, using a federated credential instead of a stored secret.

One-time setup:

1. Create an app registration and give it **Contributor** and **User Access Administrator** on the resource group (the second role lets the template create the role assignment).
2. Add a federated credential for the repo's `main` branch with issuer `https://token.actions.githubusercontent.com` and audience `api://AzureADTokenExchange`.
3. Save `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_SUBSCRIPTION_ID` as repository secrets. They are identifiers, not passwords.

## Troubleshooting notes

Problems I hit while building this, and the fixes:

- **`SubscriptionIsOverQuotaForSku`:** a new subscription had a B1 quota of 0. Fixed by requesting a quota increase on the Azure Quotas page for App Service.
- **`AADSTS700213` on the GitHub login:** GitHub's OIDC subject now includes the account and repo IDs (`repo:owner@id/repo@id:ref:...`). The federated credential's subject has to match the token exactly, so I recreated it with the ID-style subject.
- **Key Vault name conflicts:** purge protection keeps a deleted vault's name reserved. Names include `uniqueString(resourceGroup().id)`, so a new resource group gets a new name.
- **Role removal not taking effect right away:** RBAC changes can take several minutes to propagate, and App Service caches resolved Key Vault references. Re-saving the app setting forces a fresh lookup.
- **Empty `$app` in PowerShell:** variables don't survive across terminal windows. I look the name up with `az webapp list` after each deployment.

## Cost and cleanup

The B1 App Service plan is the only meaningful cost (about $13 a month while it exists). Delete everything when you're done:

```powershell
az group delete --name $rg --yes --no-wait
```

The vault stays in a soft-deleted state for 7 days because of purge protection. It costs nothing and doesn't block redeploying into a new resource group.

## What I learned

- Writing infrastructure as modular Bicep with parameters, decorators and secure inputs
- Layered network security with NSGs, service endpoints and Key Vault firewall rules
- Passwordless access with managed identities and Key Vault references
- Keyless CI/CD using OIDC federation with GitHub Actions
- Debugging real Azure issues: quotas, RBAC propagation delay and federated credential matching