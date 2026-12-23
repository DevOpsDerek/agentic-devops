# Setup guide

One-time setup so GitHub can deploy to Azure without storing any cloud password.

## Before you start

- **Rename the repository first, if you plan to.** Azure trusts sign-ins from one exact repository name.
- Use an Azure account that can create resource groups and role assignments (Owner on the subscription).
- Install the [Azure CLI](https://learn.microsoft.com/cli/azure/), [Terraform](https://developer.hashicorp.com/terraform) 1.9 or newer, the [GitHub CLI](https://cli.github.com/) and `jq`.

## 1. Run the setup script

```bash
az login
gh auth login
./scripts/setup-azure.sh
```

It shows the subscription and repository it will use, then the Terraform plan, and waits for a yes at both points. It creates:

| What | Why |
| --- | --- |
| A resource group for each of dev, test and prod | Each pipeline identity is limited to its own |
| One shared container registry | Test and prod run the image that dev ran |
| A deploy identity per environment | GitHub signs in as this, using OIDC |
| An app identity per environment | The running app uses this to pull its image |
| A storage account with one state container per environment | Dev cannot read prod's Terraform state |
| GitHub environments with their variables | Only `main` can deploy, and prod waits for approval |

The bootstrap state stays in `infra/bootstrap/terraform.tfstate` on your machine. Keep it: you need it to change or remove these resources. Git ignores it.

## 2. Turn deployments on

```bash
gh variable set AZURE_DEPLOY_ENABLED --body true
gh workflow run CD
```

This must be a repository variable, not an environment one. Until it is `true`, CD publishes a signed image and rehearses promoting it, then skips the deployment.

## 3. Delete the app when you have finished

Run the **Tear down** workflow for each environment. The registry, state storage and identities stay, so the next deployment needs no setup. The registry is the only one of those with a fixed daily charge.

To remove everything, tear down each environment, then run `terraform destroy` in `infra/bootstrap`.

## Optional: AI agents

Six agent workflows can comment or suggest changes. They are off by default. To use them, add a `COPILOT_GITHUB_TOKEN` secret and set the repository variable `AGENTS_ENABLED` to `true`. The one that reviews Dependabot updates also needs the token under **Settings > Secrets and variables > Dependabot**, because GitHub keeps Actions secrets away from Dependabot.
