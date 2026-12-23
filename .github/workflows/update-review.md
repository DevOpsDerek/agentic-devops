---
on:
  pull_request:
    types: [opened, reopened]
  bots: ["dependabot[bot]"]

if: vars.AGENTS_ENABLED == 'true' && github.event.pull_request.user.login == 'dependabot[bot]'

permissions:
  contents: read
  pull-requests: read

engine: copilot
timeout-minutes: 15

inlined-imports: true
imports:
  - DevOpsDerek/workflows/.github/workflows/shared/agentic/update-review.md@4129127596b5214154445017f398f0bae96ff173

tools:
  github:
    toolsets: [repos, pull_requests]
    allowed: [get_file_contents, pull_request_read]
---

# Update Review Agent

Follow the imported update-review instructions for this pull request.

## Context

- NuGet packages are used in `src/Api` and `tests/Api.Tests`, Terraform providers in
  `infra/` and `infra/bootstrap/`, and actions in `.github/workflows/`.
- Major versions of .NET, NuGet packages and the azurerm provider are held back on
  purpose, and are upgraded by hand.
- Actions are pinned to full commits. An update should change the commit and the
  version comment beside it together.
