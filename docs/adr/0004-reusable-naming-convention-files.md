# 4. Share naming defaults through convention files

- **Status:** Accepted
- **Date:** 2026-10-31 (command renamed 2026-11-01)
- **Recorded:** 2026-12-15, retrospectively

> **Reconstructed.** The context and reasons below are inferred from the code, comments and git history, not written down when the decision was made. Correct anything that doesn't match why it was actually decided.

## Context

Most of a team's names share the same segments: an organisation or workload prefix, an environment suffix, a region, a separator, casing and instance number padding. Repeating them on every call is tedious and lets people drift from the agreed convention. PowerShell's own `$PSDefaultParameterValues` can set defaults, but only per session, per user, and not in a form that's easy to review or share.

## Decision

`New-CafNamingConvention` saves a convention to a JSON file: `Prefix`, `Suffix`, `Region`, `Separator`, `Casing`, `InstanceNumberPadding` and `RandomSuffixLength`. The name commands take `-ConventionPath` and use the file's values for any parameter not given explicitly. Explicit parameters, including values bound from piped objects, always win.

The command was first called `New-CafResourceNamingConvention` (2026-10-31) and renamed to `New-CafNamingConvention` on 2026-11-01.

## Consequences

- A team can commit one convention file next to its infrastructure code and get consistent names from it.
- The file is readable and can be edited by hand or reviewed in a pull request.
- The name commands have to track which parameters were given explicitly, including per piped object, so the file only fills real gaps. That tracking caused bugs, where one piped object's value counted as explicit for the next object, fixed in 0.9.1.
- The file's fields are part of the module's public interface under [ADR 10](0010-generated-names-are-part-of-the-version-contract.md): renaming or removing one is a breaking change.
