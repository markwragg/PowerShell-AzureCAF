# 1. Bundle naming data as static JSON

- **Status:** Accepted
- **Date:** 2024-08-31 (refined 2026-10-31)
- **Recorded:** 2026-12-15, retrospectively

> **Reconstructed.** The context and reasons below are inferred from the code, comments and git history, not written down when the decision was made. Correct anything that doesn't match why it was actually decided.

## Context

Generating a CAF-style name needs two kinds of data: the abbreviation for each resource type (and later each region), and the naming rules Azure enforces (length, allowed characters, casing, scope). Azure doesn't offer one authoritative API for either. Microsoft publishes the abbreviations as a documentation page, and the naming rules are spread across per-service documentation, much of it incomplete. The [aztfmod/terraform-provider-azurecaf](https://github.com/aztfmod/terraform-provider-azurecaf) project had already collected and tested the naming rules as regular expressions in a `resourceDefinition.json` file.

Live lookups would need network access and, for anything from Azure itself, a signed-in Az session.

## Decision

The module ships its data as JSON files inside the module (`AzureCAF/Private/resourceDefinition.json`, and from 2026-11-01 `regionDefinition.json`) and never calls Azure or the web at run time.

The first version (2024-08-31) used aztfmod's data as-is, keyed by Terraform resource name. The 2026-10-31 rewrite re-keyed it by ARM resource type and joined Microsoft's CAF abbreviations with aztfmod's naming rules (matched by abbreviation), keeping aztfmod's data only for its rules, not its Terraform-specific names.

## Consequences

- The module works offline, needs no `Connect-AzAccount`, and gives the same output for the same input on any machine.
- No dependency on the Az modules.
- The data goes out of date as Azure adds resource types and regions, so it has to be refreshed deliberately: see [ADR 7](0007-data-updates-only-through-a-reviewed-weekly-pull-request.md).
- `Get-CafRegion` is a lookup over the bundled list, not a replacement for `Get-AzLocation`, and its help says so.
- Anything that needs live Azure state, such as checking whether a globally unique name is already taken, has to be an opt-in addition rather than part of the core.
