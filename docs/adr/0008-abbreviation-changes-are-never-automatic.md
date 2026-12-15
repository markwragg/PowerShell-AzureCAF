# 8. Abbreviation changes are never automatic, and old abbreviations keep working

- **Status:** Accepted
- **Date:** 2026-12-15
- **Recorded:** 2026-12-15

## Context

A resource type's or region's abbreviation is part of every name generated for it. Changing it changes those names: an existing resource's name no longer matches what the module generates, and scripts that pass the old abbreviation to `-Alias` or `-Region` stop working. The unannounced `opic` to `lac` change in 0.9.1 did both ([ADR 7](0007-data-updates-only-through-a-reviewed-weekly-pull-request.md)).

Abbreviations still sometimes need to change: when Microsoft publishes an official one for something the module had to invent (`opic` became `lac`), or when the module's choice turns out to differ from Microsoft's (Spain Central `esc` became Microsoft's `spc`, see [ADR 9](0009-region-abbreviations-come-from-microsofts-geo-codes.md)).

## Decision

- The refresh scripts never change an existing entry's abbreviation, even with `-AutoApply`. They report the difference as a breaking change for review, with a reminder to keep the old value.
- When a maintainer does change one, the old abbreviation goes into the entry's `PreviousSlugs` array, in `resourceDefinition.json` or `regionDefinition.json`.
- `-Alias` and `-Region` still accept a previous abbreviation, with a warning naming the current one. Names are always generated with the current abbreviation.
- A previous abbreviation only matches exactly, never as part of a longer value, and any current value wins over it, so an abbreviation that has moved to another entry resolves to its new owner.
- The region refresh script treats previous abbreviations as taken, so a new region can't be given one.
- The change ships in a major release, marked `[Breaking]` in the changelog ([ADR 10](0010-generated-names-are-part-of-the-version-contract.md)).

## Consequences

- Users' scripts keep running after an abbreviation change and are told what to switch to. Their newly generated names still change, which is why it's a major release.
- `PreviousSlugs` only grows. A test checks that no previous abbreviation is also a current one.
- Reviewing the weekly refresh pull request includes deciding whether to adopt any reported abbreviation change.
