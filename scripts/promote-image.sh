#!/usr/bin/env bash
# Copy a signed image into another registry without changing it.
#
#   scripts/promote-image.sh <repository@sha256:...> <target repository> <tag>
#
# Refuses the image unless the shared release workflow signed it, for this
# repository, from main. Prints the copy's address, pinned by digest.
set -euo pipefail

source="${1:-}" target="${2:-}" tag="${3:-}"
if [[ ! "${source}" =~ @sha256:[0-9a-f]{64}$ || -z "${target}" || -z "${tag}" ]]; then
  echo "Usage: scripts/promote-image.sh <repository@sha256:...> <target repository> <tag>" >&2
  exit 2
fi

cosign verify "${source}" \
  --certificate-identity-regexp '^https://github\.com/DevOpsDerek/workflows/\.github/workflows/container-release\.yml@' \
  --certificate-github-workflow-repository "${GITHUB_REPOSITORY:-DevOpsDerek/azure-delivery-platform}" \
  --certificate-github-workflow-ref "${SIGNED_FROM:-refs/heads/main}" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com >/dev/null
echo "Signature is valid: ${source}" >&2

# Copies the manifest as it is, so the digest that was scanned and signed is the one that runs.
docker buildx imagetools create --prefer-index=false --tag "${target}:${tag}" "${source}" >&2
digest="$(docker buildx imagetools inspect "${target}:${tag}" --format '{{json .Manifest}}' | jq -r .digest)"
if [[ "${digest}" != "${source#*@}" ]]; then
  echo "The copy has digest ${digest}, not ${source#*@}." >&2
  exit 1
fi
echo "${target}@${digest}"
