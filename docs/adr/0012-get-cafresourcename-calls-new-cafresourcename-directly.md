# 12. `Get-CafResourceName` calls `New-CafResourceName` directly for each object

- **Status:** Accepted
- **Date:** 2026-12-15
- **Recorded:** 2026-12-15

## Context

`Get-CafResourceName` returns only the names from `New-CafResourceName` ([ADR 6](0006-new-returns-objects-get-returns-strings.md)). Since 2026-11-02 it did this as a proxy command: a steppable pipeline running `New-CafResourceName @PSBoundParameters | ForEach-Object Name`, fed one piped object at a time. The proxy was chosen because calling `New-CafResourceName @PSBoundParameters` directly has a known PowerShell problem: a parameter bound from one piped object stays in `$PSBoundParameters` for the next object, even when that object doesn't have the property, so one row's `-Suffix` would leak into the next row.

On 2026-12-15 it turned out that `Get-CafResourceName -ErrorVariable` and `-WarningVariable` never collected anything. Errors, such as a name that fails validation, and warnings were shown, but scripts checking the variables missed them. A test module showed the cause: in a steppable pipeline with a second stage (here `ForEach-Object Name`), errors and warnings from the first command don't reach the outer command's `-ErrorVariable` and `-WarningVariable`. Forwarding those parameters to the inner command made it worse, because it reset the caller's variables with lists of its own.

Alternatives considered:

- A single-stage steppable pipeline that hands output back to the proxy (`Begin($true)`) broke pipeline parameter binding.
- A hidden switch on `New-CafResourceName` to return only names would have added an internal option to a public command.

## Decision

`Get-CafResourceName` calls `New-CafResourceName` directly for each piped object and returns each result's `Name`. The leak is handled the same way `New-CafResourceName` already handles it for itself: the command records which parameters came from the command line in `begin`, and after each object removes every other key from `$PSBoundParameters`.

The common parameters that collect output (`-ErrorVariable`, `-WarningVariable`, `-InformationVariable`, `-OutVariable`, `-OutBuffer`, `-PipelineVariable`) are handled by `Get-CafResourceName` itself and not forwarded.

## Consequences

- `-ErrorVariable` and `-WarningVariable` collect what `New-CafResourceName` writes, and `-OutVariable` collects the name strings `Get-CafResourceName` returns. Tests cover each, and the error and warning tests fail against the old proxy.
- Piped rows still don't leak values into each other. A test covers this.
- `New-CafResourceName`'s `begin` block, including loading a `-ConventionPath` file, now runs once per piped object. Piping all 282 resource types takes about 1.3 seconds instead of 0.8.
