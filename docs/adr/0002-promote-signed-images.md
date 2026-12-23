# ADR 0002: Promote one signed image, and check it at every environment

- **Status:** accepted
- **Date:** 2026-12-23

## Context

The build job passed the image to each deployment as a workflow file. Every environment did deploy the same image, but nothing proved it. A deployment would have accepted any file with the right name, and there was no way to ask later which build a running image came from.

## Decision

1. The [shared release workflow](https://github.com/DevOpsDerek/workflows/blob/main/docs/catalog.md#release-a-container-image) builds, tests, scans, publishes and signs the image once.
2. Before each deployment, `scripts/promote-image.sh` checks that the image was signed by that workflow, for this repository, from `main`. If not, the deployment stops.
3. The script copies the image to Azure without rebuilding it, and fails if the digest changes.
4. Every CD run rehearses steps 2 and 3 against a throwaway registry, even while Azure deployments are switched off.

## Consequences

- An image that skipped the tests or the scan cannot be deployed, even by someone who can push to the registry.
- Signing uses the pipeline's own short-lived identity, so there is no signing key to store, rotate or leak.
- Deployment now depends on GitHub's registry and on the public Sigstore service being up.
- The check runs in the pipeline. Someone with direct access to Azure could still run a different image. Container Apps has no admission policy that would refuse it, so that access is limited to the pipeline's identities.
