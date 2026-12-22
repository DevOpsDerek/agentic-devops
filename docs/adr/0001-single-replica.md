# ADR 0001: Run one replica until tasks are stored outside the app

- **Status:** accepted
- **Date:** 2026-12-22

## Context

The API keeps tasks in memory. Prod was set to run two to six replicas, each with its own copy. A task created on one replica would be missing from the others, so the same request could give different answers. Adding replicas for availability made the service wrong.

## Decision

Run at most one replica in every environment. Terraform rejects any other value, and a test proves that it does.

## Consequences

- Answers are consistent, but tasks are lost when the app restarts, deploys or scales to zero.
- There is no spare replica, so this is not a highly available service and should not be described as one.
- The next step is a durable store behind the existing `ITaskStore` interface. Azure Table Storage would suit this app and cost very little. Remove the limit in the same change.

## Alternatives considered

- **Sticky sessions:** hides the problem from one user at a time and still loses data.
- **A database now:** the right end state, but it adds cost and a secret or role to manage before the pipeline has been proven.
