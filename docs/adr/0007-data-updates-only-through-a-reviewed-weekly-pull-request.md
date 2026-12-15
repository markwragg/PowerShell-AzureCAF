# 7. Data updates arrive only through a reviewed weekly pull request

- **Status:** Accepted
- **Date:** 2026-12-15
- **Recorded:** 2026-12-15

## Context

The bundled data ([ADR 1](0001-bundle-naming-data-as-static-json.md)) goes out of date as Azure adds resource types and Microsoft updates its abbreviations. From 2026-10-31 the Build workflow ran `Build/Update-ResourceDefinition.ps1 -AutoApply` on every push to `main` and committed the result straight back to `main`.

That step changed the abbreviation for Log Analytics dedicated clusters from `opic` to `lac` after Microsoft published one. Nobody reviewed it and the changelog didn't mention it, so 0.9.1 changed generated names and broke `-Alias opic` without warning. There was also no regular refresh of `regionDefinition.json` at all.

## Decision

- The drift step was removed from the Build workflow.
- A separate *Refresh definitions* workflow (`.github/workflows/refresh-definitions.yml`) runs every Monday at 06:00 UTC, and on demand. It runs `Update-ResourceDefinition.ps1` and `Update-RegionDefinition.ps1` with `-AutoApply`, then opens or updates one pull request on the `automation/refresh-definitions` branch, with both drift reports in its description.
- `-AutoApply` only makes mechanical changes: new resource types whose rules can be copied from an existing entry with the same abbreviation, new regions with an unused abbreviation, and display name and paired region updates. Anything that needs judgement is only reported. Changes to existing abbreviations are never applied: see [ADR 8](0008-abbreviation-changes-are-never-automatic.md).
- The workflow uses a `GH_PAT` secret when it's set, because pull requests opened with the default `GITHUB_TOKEN` don't trigger the Build checks.

## Consequences

- Every data change is reviewed and merged by a person, and the decision is visible in the pull request.
- New Azure resource types and regions can take up to a week to reach `main`, plus however long the pull request waits, plus a release.
- A data change still only reaches users when someone releases it, and the release has to be versioned according to [ADR 10](0010-generated-names-are-part-of-the-version-contract.md).
- The workflow depends on the upstream pages keeping their structure. `Update-RegionDefinition.ps1` stops with an error if any source parses to nothing. `Update-ResourceDefinition.ps1` doesn't: an empty parse would show up as every entry reported removed, which `-AutoApply` never acts on, so the data stays intact but the run doesn't fail.
