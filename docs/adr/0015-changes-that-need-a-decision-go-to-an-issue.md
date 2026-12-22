# 15. Data changes that need a decision go to an issue

- **Status:** Accepted
- **Date:** 2026-12-22
- **Recorded:** 2026-12-22

## Context

The weekly refresh ([ADR 7](0007-data-updates-only-through-a-reviewed-weekly-pull-request.md)) opens a pull request with the drift reports in its description. The first scheduled run, on 2026-12-21, showed two problems:

- **A pull request is only opened when there's a mechanical change to commit.** Anything that's only reported, including a changed abbreviation ([ADR 8](0008-abbreviation-changes-are-never-automatic.md)), was left in the summary and artifact of a successful run unless a mechanical change turned up in the same week.
- **The reports were mostly known differences.** 72 of the 73 resource type differences listed were types the module has that Microsoft's guide doesn't, or rows deliberately left out. The one new row was easy to miss.

Opening a pull request every week wasn't an option, because GitHub doesn't allow one with no changes. Failing the run would send a notification, but would look the same as a broken scraper.

## Decision

- Each refresh script can write a list of just the items that need a decision (`-ReviewPath`). `Build/Update-ReviewIssue.ps1` keeps one open issue, labelled `data-review`, matching those lists. It comments when the list changes, and closes the issue when nothing is left.
- Differences in resource types that have been looked at and kept are recorded in `Build/reviewedDrift.json`. The report counts them but doesn't list them. An entry includes the abbreviation, so a later change to it is reported again.
- A check that didn't finish never closes the issue.

The rest of ADR 7 still applies: mechanical changes arrive through the reviewed pull request, and nothing else is applied automatically.

## Consequences

- A decision that's needed is visible, and sends a notification, whether or not there's a pull request that week.
- A resource type added by hand that isn't on Microsoft's guide is reported until it's added to `reviewedDrift.json`.
- Closing the issue without dealing with its items means the next refresh opens a new one.
- `Update-ResourceDefinition.ps1` now stops with an error if it can't parse anything from the guide, as the region script already did. Otherwise a change to the page's layout would list nearly every resource type in the issue.
