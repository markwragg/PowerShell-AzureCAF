# 2. Validate every generated name against the resource type's rules

- **Status:** Accepted
- **Date:** 2024-08-31
- **Recorded:** 2026-12-15, retrospectively

> **Reconstructed.** The context and reasons below are inferred from the code, comments and git history, not written down when the decision was made. Correct anything that doesn't match why it was actually decided.

## Context

A name built from a prefix, abbreviation, suffix, region and instance number can still break Azure's rules for that resource type: too long, a character the type doesn't allow, uppercase where only lowercase is accepted, or a required format (a DNS zone needs a dot). Azure only reports this at deployment time, often well after the name was chosen and written into templates or scripts.

The data from [ADR 1](0001-bundle-naming-data-as-static-json.md) includes a validation regex per resource type, as well as a pattern of characters to strip.

## Decision

Name generation cleans and fits the name to the rules (strips disallowed characters unless `-NoClean` is used, lowercases where required, trims to the maximum length with a warning), then checks the final name against the resource type's validation regex. If it still doesn't match, the command writes a non-terminating error instead of returning the name.

The check is case-sensitive (`-cnotmatch`), the same as `Test-CafResourceName`, so the module never generates a name that it, or Azure, would reject for its casing.

## Consequences

- A name the module returns is one Azure accepts for that resource type, as far as the rules in the data are accurate.
- A few resource types can't be generated from the usual segments at all (DNS zones and private DNS zones need a dot, OperationsManagement solutions need a `Name(Type)` format). For those the command errors rather than returning something unusable.
- `Test-CafResourceName` uses the same rules, so names from other sources can be checked the same way.
- Wrong or outdated rules in the data cause false errors or false passes, so rule fixes are part of the data's maintenance. A rule fix that only changes names Azure would have rejected is a patch release under [ADR 10](0010-generated-names-are-part-of-the-version-contract.md).
