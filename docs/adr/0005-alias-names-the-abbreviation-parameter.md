# 5. `-Alias` names the abbreviation parameter

- **Status:** Accepted
- **Date:** 2026-10-31 (reaffirmed 2026-12-15)
- **Recorded:** 2026-12-15, retrospectively

## Context

Besides the ARM resource type, users can identify a resource type by its CAF abbreviation, such as `vm` or `kv`. The same value goes by three names: Microsoft's documentation calls it an *abbreviation*, while the data file and the output objects call it `Slug`.

Before v1, renaming the parameter to `-Abbreviation` was considered, because "alias" also has other meanings: PowerShell command and parameter aliases, and Azure Policy aliases.

## Decision

The parameter stays `-Alias`, with `-Slug` as a parameter alias, on `New-CafResourceName`, `Get-CafResourceName`, `Test-CafResourceName` and `Get-CafResourceType`.

It was chosen as a shorter alternative to `-Abbreviation`. PowerShell users understand that a parameter called `-Alias` is not the same thing as a PowerShell alias, so the rename wasn't worth the churn.

## Consequences

- Short commands such as `Get-CafResourceName -Alias kv -Prefix contoso` stay short.
- The `-Slug` parameter alias means objects from `Get-CafResourceType`, which have a `Slug` property, bind to it when piped.
- Help text and documentation describe the value as the CAF abbreviation, so the parameter name isn't the only explanation.
- The question is settled for v1: renaming it later would be a breaking change under [ADR 10](0010-generated-names-are-part-of-the-version-contract.md).
