---
on:
  pull_request:
    types: [opened, synchronize, ready_for_review]
    paths:
      - "infra/**"

if: vars.AGENTS_ENABLED == 'true' && github.event.pull_request.draft == false

permissions:
  contents: read
  pull-requests: read

engine: copilot
timeout-minutes: 15

inlined-imports: true
imports:
  - DevOpsDerek/workflows/.github/workflows/shared/agentic/infrastructure-review.md@4129127596b5214154445017f398f0bae96ff173

tools:
  github:
    toolsets: [repos, pull_requests]
    allowed: [get_file_contents, pull_request_read]
---

# Infrastructure Review Agent

Follow the imported infrastructure-review instructions for this pull request.

## Context

- `infra/` is one Terraform root used for dev, test and prod. The differences are in
  `infra/envs/`, so a change to the shared code reaches all three.
- `infra/bootstrap/` is applied by hand, once. It holds the deploy identities, their
  roles, the shared registry and the Terraform state storage. Losing any of these
  stops every environment, so put a change here first.
- The app runs a single replica on purpose, and keeps its tasks in memory. A change
  that restarts it loses them.
- One accepted exception is recorded beside the state storage account. Mention it
  only if the pull request changes it.
