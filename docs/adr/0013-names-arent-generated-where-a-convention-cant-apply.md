# 13. Names aren't generated where a convention can't apply

- **Status:** Accepted
- **Date:** 2026-12-15
- **Recorded:** 2026-12-15

## Context

A generated name is built from prefixes, the resource type's abbreviation, suffixes, a region abbreviation, an instance number and a random suffix, then checked against the type's rules ([ADR 2](0002-validate-every-generated-name.md)). For three resource types, something other than a naming convention decides the name:

- **DNS zones** (`Microsoft.Network/dnsZones`): the name is the domain, e.g. `contoso.com`.
- **Private DNS zones** (`Microsoft.Network/privateDnsZones`): the name is the domain, e.g. `contoso.internal`, or the fixed name Private Link needs, e.g. `privatelink.blob.core.windows.net`.
- **Log Analytics solutions** (`Microsoft.OperationsManagement/solutions`): Azure requires the name `SolutionType(WorkspaceName)`, e.g. `ContainerInsights(log-contoso)`.

A generated name for these types always failed validation, with an error that only quoted the pattern. The one exception was passing the domain in `-Suffix`, which gave a name that passed validation but that no one would choose, such as `dnsz-contoso.com`: the abbreviation always comes first.

Three alternatives were considered:

- **Return the incomplete name with a warning**, for the caller to add the domain. It breaks ADR 2's promise that every name returned is valid, and a script passing `.Name` straight to Azure would get a confusing error from Azure instead of a clear one from the module. Joining a convention name onto a domain also gives names like `dnsz-app-prod.contoso.com`, which isn't how zones are named.
- **A parameter to leave the abbreviation out**, so `-Suffix contoso.com` gives `contoso.com`. That adds a parameter only these types need, and the result is just the value passed in.
- **Skip these types without an error when piped.** That's quieter, but a script would get fewer names than it asked for with nothing to say why.

## Decision

- `resourceDefinition.json` entries can have an optional `NoConventionReason` field. It's set for the three types above and says what the name should be instead.
- `New-CafResourceName`, and so `Get-CafResourceName`, refuse a type with `NoConventionReason` before building anything. They write a non-terminating `InvalidOperation` error that includes the reason, with the resource type as its target object. A piped batch carries on with the remaining objects.
- `Get-CafResourceType` returns `NoConventionReason` as a property, empty for other types.
- `Test-CafResourceName` still checks names for these types, so their validation rules are kept accurate.
- The field is maintained by hand. The weekly refresh ([ADR 7](0007-data-updates-only-through-a-reviewed-weekly-pull-request.md)) keeps existing entries' fields, and a new entry has no reason until someone adds one.

## Consequences

- The error explains what to do, instead of quoting a regular expression.
- Every name the module returns is still valid and usable, as ADR 2 promises.
- Refusing a type is a change to generated names under [ADR 10](0010-generated-names-are-part-of-the-version-contract.md): from 1.0.0, adding `NoConventionReason` to a type whose names could previously be generated is a major change. Removing it is a minor one.
- Piping every resource type into `New-CafResourceName` now gives an error for each of these types. A script that should skip them can filter on `NoConventionReason` first.
- Making the field effective also fixed two validation bugs that the old, always-failing generation had hidden. The private DNS zone rules treated `.` as an invalid character, and the solution rules rejected digits in the workspace name.
- A type whose names are fixed by Azure, such as a child resource that is always named `default`, would be a candidate for the same treatment if it's ever added to the data.
