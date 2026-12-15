# 10. Generated names are part of the version contract

- **Status:** Accepted
- **Date:** 2026-12-15
- **Recorded:** 2026-12-15

## Context

Semantic versioning usually covers a module's commands, parameters and output shapes. For this module the most important output is the name itself: names go into templates and onto real resources, and a name that changes between versions leaves existing resources out of step with newly generated names.

Names depend on the bundled data as much as on the code, and the data now changes regularly through the weekly refresh ([ADR 7](0007-data-updates-only-through-a-reviewed-weekly-pull-request.md)). Without a rule, a data update could change names in what looks like a routine release, as `opic` to `lac` did in 0.9.1.

The build's deploy step releases the next patch version unless the CHANGELOG's `## !Deploy` heading names one.

## Decision

From 1.0.0 the module follows semantic versioning, and **for the same full input values, a generated name only changes in a major release.** Data changes are classed the same way as code changes:

- **Major:** a changed abbreviation for an existing resource type or region, a naming rule change that changes a name that was valid before, a removed resource type or region, or a removed or renamed command, parameter, output property or convention file field.
- **Minor:** new resource types and regions, new commands and parameters.
- **Patch:** corrected display names, paired regions and documentation, and bug fixes, including naming rule fixes that only change names Azure would have rejected.

Only full values are covered. A partial value that resolves today can become ambiguous when entries are added, which is a minor release: see [ADR 11](0011-partial-matches-warn-instead-of-failing.md).

The rules are in the README's Versioning section, and CONTRIBUTING explains how to pick the version, including that a minor or major release must name its version in the heading, for example `## !Deploy 1.1.0`.

## Consequences

- Users can take minor and patch releases without their names changing, and know a major release needs checking.
- Abbreviation fixes and naming rule corrections that change valid names have to wait for, or trigger, a major release.
- Releasing takes a deliberate decision about the version: a bare `## !Deploy` is only right for a patch.
- Before 1.0.0 (0.x), breaking changes are released as minor versions, as 0.10.0 is.
