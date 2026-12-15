# 6. `New-CafResourceName` returns objects, `Get-CafResourceName` returns strings

- **Status:** Accepted
- **Date:** 2026-11-02
- **Recorded:** 2026-12-15, retrospectively

> **Reconstructed.** The context and reasons below are inferred from the code, comments and git history, not written down when the decision was made. Correct anything that doesn't match why it was actually decided.

## Context

Most of the time a caller wants just the name, as a string to drop into a template or another command. When generating names in bulk, though, for example piping a CSV of resources through, the caller needs to know which input produced which name: the resolved resource type, abbreviation, instance number and random suffix.

On 2026-10-31 `Get-CafResourceName` had an `-AsObject` switch for this. A switch that changes a command's output type makes its output harder to describe in help and harder to use predictably in pipelines.

## Decision

Two commands share one implementation:

- `New-CafResourceName` does the work and returns an object for each name, with `Name`, `ResourceType`, `Resource`, `Slug`, `TerraformResourceType`, `InstanceNumber` and `RandomSuffix`. It uses the `New` verb because it creates a new result object, not because it changes anything outside PowerShell.
- `Get-CafResourceName` takes the same parameters, forwards them to `New-CafResourceName`, and returns only each result's `Name` as a string.

`-AsObject` was dropped.

## Consequences

- Each command has one output type, documented in its help.
- The two commands' parameters must stay identical, so every parameter change is made in both places. Their help is kept in step too.
- `Get-CafResourceName` has to forward pipeline input correctly per object, which turned out to be subtle: see [ADR 12](0012-get-cafresourcename-calls-new-cafresourcename-directly.md).
