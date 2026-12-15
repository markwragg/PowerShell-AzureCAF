# 11. Partial matches warn instead of failing

- **Status:** Accepted
- **Date:** 2026-12-15
- **Recorded:** 2026-12-15

## Context

Since 2026-10-31 (2026-11-01 for `-Region`), `-ResourceType`, `-Resource`, `-TerraformResourceType`, `-Alias` and `-Region` match a value exactly first, and only if nothing matches exactly fall back to matching it as part of a longer value, so `vaults` finds `Microsoft.KeyVault/vaults`. That's convenient at the command line.

A partial value only works while it matches one entry, and the weekly refresh ([ADR 7](0007-data-updates-only-through-a-reviewed-weekly-pull-request.md)) keeps adding entries. The module's own help example, `-ResourceType KeyVault`, had already stopped working: it now also matches `Microsoft.KeyVault/managedHSMs`. A script using a partial value can break in a minor release, which [ADR 10](0010-generated-names-are-part-of-the-version-contract.md) otherwise promises won't happen.

Requiring exact values was considered. It would break existing scripts and make interactive use clumsier, and tightening it after 1.0.0 would itself be a breaking change.

## Decision

- Partial values keep working.
- The commands that generate or check names (`New-CafResourceName`, `Get-CafResourceName`, `Test-CafResourceName`, and `-Region` on `New-CafNamingConvention`) write a warning when a value only matched partially, naming the full value to use instead.
- The search commands, `Get-CafResourceType` and `Get-CafRegion`, still match partially without a warning, because searching is what they're for.
- The versioning rules cover full values only.
- The help examples use full values.

## Consequences

- Scripts that rely on partial values are told before they break, and told what to change.
- Interactive use keeps its convenience, with a warning as the cost. Tab completion always fills in the full value, which avoids the warning.
- Adding resource types or regions stays a minor release even when it makes a partial value ambiguous.
