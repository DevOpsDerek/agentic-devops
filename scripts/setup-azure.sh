#!/usr/bin/env bash
# One-time setup: creates the Azure resources the pipeline needs, then configures
# the GitHub environments. Safe to run again. Needs: az login, gh auth login.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
for tool in az gh terraform jq; do
  command -v "${tool}" >/dev/null || { echo "Install ${tool} first." >&2; exit 1; }
done

subscription_id="$(az account show --query id -o tsv)"
subscription_name="$(az account show --query name -o tsv)"
# The name must be current: Azure only trusts sign-ins from this exact repository.
repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"

echo "Azure subscription: ${subscription_name} (${subscription_id})"
echo "GitHub repository:  ${repo}"
read -r -p "Set up this repository to deploy to this subscription? [y/N] " answer
[[ "${answer}" == [yY] ]] || exit 1

for provider in Microsoft.App Microsoft.ContainerRegistry Microsoft.ManagedIdentity Microsoft.OperationalInsights Microsoft.Storage; do
  az provider register --namespace "${provider}" --wait
done

# State access is by sign-in, not storage keys.
export ARM_STORAGE_USE_AZUREAD=true
terraform -chdir="${root}/infra/bootstrap" init -input=false -lockfile=readonly
terraform -chdir="${root}/infra/bootstrap" apply \
  -var="subscription_id=${subscription_id}" \
  -var="github_org=${repo%%/*}" \
  -var="github_repo=${repo##*/}"

outputs="$(terraform -chdir="${root}/infra/bootstrap" output -json)"
value() { jq -r "$1" <<<"${outputs}"; }
reviewer_id="$(gh api user --jq .id)"

for environment in dev test prod; do
  # Only main can deploy. Prod also waits for your approval.
  reviewers='[]'
  if [[ "${environment}" == prod ]]; then
    reviewers="[{\"type\":\"User\",\"id\":${reviewer_id}}]"
  fi
  jq -n --argjson reviewers "${reviewers}" \
    '{reviewers: $reviewers, deployment_branch_policy: {protected_branches: false, custom_branch_policies: true}}' |
    gh api -X PUT "repos/${repo}/environments/${environment}" --input - >/dev/null
  policies="$(gh api "repos/${repo}/environments/${environment}/deployment-branch-policies" --jq '.branch_policies[].name')"
  if ! grep -qx main <<<"${policies}"; then
    gh api -X POST "repos/${repo}/environments/${environment}/deployment-branch-policies" -f name=main >/dev/null
  fi

  gh variable set AZURE_CLIENT_ID --repo "${repo}" --env "${environment}" --body "$(value ".deploy_identity_client_ids.value.${environment}")"
  gh variable set AZURE_TENANT_ID --repo "${repo}" --env "${environment}" --body "$(value .tenant_id.value)"
  gh variable set AZURE_SUBSCRIPTION_ID --repo "${repo}" --env "${environment}" --body "${subscription_id}"
  gh variable set STATE_STORAGE_ACCOUNT --repo "${repo}" --env "${environment}" --body "$(value .state_storage_account_name.value)"
  gh variable set ACR_NAME --repo "${repo}" --env "${environment}" --body "$(value .container_registry_name.value)"
done

echo
echo "Azure and GitHub are ready. To allow deployments and start the first one:"
echo "  gh variable set AZURE_DEPLOY_ENABLED --repo ${repo} --body true"
echo "  gh workflow run CD --repo ${repo}"
echo "Role changes can take a few minutes to reach Azure. If the first run is refused, run it again."
