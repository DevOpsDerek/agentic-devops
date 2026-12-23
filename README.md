# Azure delivery platform

[![CI](https://github.com/DevOpsDerek/azure-delivery-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/DevOpsDerek/azure-delivery-platform/actions/workflows/ci.yml)
[![CD](https://github.com/DevOpsDerek/azure-delivery-platform/actions/workflows/cd.yml/badge.svg)](https://github.com/DevOpsDerek/azure-delivery-platform/actions/workflows/cd.yml)

A complete route from a pull request to a running service on Azure: build, test, scan, then promote one image through dev, test and prod. The app is a small .NET API. The delivery platform around it is the point.

**Status:** every pull request builds, runs and scans the container. Every change to `main` publishes a signed image and rehearses promoting it. The Azure deployment is written but has not run yet, because it needs the [one-time setup](docs/SETUP.md).

## How it works

```mermaid
flowchart LR
    pr[Pull request] --> ci[CI<br/>test, scan, run container]
    ci --> build[Build image once]
    build --> sign[Sign and publish]
    sign --> dev[Dev]
    dev --> test[Test]
    test -->|approval| prod[Prod]
    acr[(Shared registry)] --- dev & test & prod
```

| Decision | How |
| --- | --- |
| **No stored cloud passwords** | GitHub signs in to Azure with OIDC, and only `main` can deploy |
| **Small blast radius** | Each environment's identity can change only its own resource group and read only its own Terraform state |
| **No rights to grant access** | Roles are assigned once in [bootstrap](infra/bootstrap/main.tf), so the pipeline cannot give itself more |
| **The same image everywhere** | Built and signed once. Each environment [checks the signature](docs/adr/0002-promote-signed-images.md) and deploys by digest, and Terraform rejects a tag |
| **Broken builds stop early** | CI starts the container read-only, with no Linux capabilities, and checks that it responds |
| **Cheap to try** | One workflow tears an environment down when you have finished |

Known limit: tasks are held in memory, so the app runs as a single replica. [ADR 0001](docs/adr/0001-single-replica.md) explains why and what comes next.

## Try it locally

You need Docker.

```bash
docker build -f src/Api/Dockerfile -t tasks .
docker run --rm -p 8080:8080 --read-only --tmpfs /tmp --cap-drop ALL tasks
curl http://localhost:8080/healthz
```

To work on the code, install the .NET 10 SDK and run `dotnet test AgenticDevOps.sln`.

## What is checked on every pull request

| Area | Checks |
| --- | --- |
| App | Formatting, build, tests, 60% minimum coverage, CodeQL |
| Container | Builds, starts locked down, responds, does not run as root, no fixable high or critical vulnerabilities |
| Terraform | Format, validate, TFLint, Trivy, and tests against a mocked Azure provider |
| Workflows and docs | actionlint, markdownlint, actions pinned to full commits |

The Terraform and container checks come from my [shared workflows](https://github.com/DevOpsDerek/workflows), so every repository uses the same ones.

## Where things are

| Path | Contents |
| --- | --- |
| `src/`, `tests/` | The API and its tests |
| `infra/` | The app's Azure resources, the same code for every environment |
| `infra/bootstrap/` | Run once: identities, roles, registry, state storage |
| `.github/workflows/` | CI, CD, deploy, tear down |
| `scripts/` | Smoke test, image promotion and Azure setup |
| `docs/` | [Setup](docs/SETUP.md) and decisions: [one replica](docs/adr/0001-single-replica.md), [signed images](docs/adr/0002-promote-signed-images.md) |

## AI agents

Six optional [GitHub agent workflows](https://github.com/github/gh-aw) can explain what an infrastructure change would do, say whether a dependency update could break something, triage issues, diagnose failed builds, and suggest documentation or test changes. They are **off by default**. They can only comment, open an issue or open a draft pull request: they cannot merge, deploy or change infrastructure. See [AGENTS.md](AGENTS.md).

After editing an agent's `.md` file, run `gh aw compile` (v0.89.21) and commit the `.lock.yml` with it.

## Licence

[MIT](LICENSE)
