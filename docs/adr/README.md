# Architecture decision records

Each record explains one significant decision about the AzureCAF module: the situation, what was decided and why, and what follows from it. They're numbered in the order the decisions were made.

ADRs 1 to 12 were written on 2026-12-15, after the fact.

| # | Decision | Date |
|---|----------|------|
| [1](0001-bundle-naming-data-as-static-json.md) | Bundle naming data as static JSON | 2024-08-31 |
| [2](0002-validate-every-generated-name.md) | Validate every generated name against the resource type's rules | 2024-08-31 |
| [3](0003-support-windows-powershell-and-powershell-7.md) | Support Windows PowerShell 5.1 and PowerShell 7 | 2026-10-31 |
| [4](0004-reusable-naming-convention-files.md) | Share naming defaults through convention files | 2026-10-31 |
| [5](0005-alias-names-the-abbreviation-parameter.md) | `-Alias` names the abbreviation parameter | 2026-10-31 |
| [6](0006-new-returns-objects-get-returns-strings.md) | `New-CafResourceName` returns objects, `Get-CafResourceName` returns strings | 2026-11-02 |
| [7](0007-data-updates-only-through-a-reviewed-weekly-pull-request.md) | Data updates arrive only through a reviewed weekly pull request | 2026-12-15 |
| [8](0008-abbreviation-changes-are-never-automatic.md) | Abbreviation changes are never automatic, and old abbreviations keep working | 2026-12-15 |
| [9](0009-region-abbreviations-come-from-microsofts-geo-codes.md) | Region abbreviations come from Microsoft's geo-codes | 2026-12-15 |
| [10](0010-generated-names-are-part-of-the-version-contract.md) | Generated names are part of the version contract | 2026-12-15 |
| [11](0011-partial-matches-warn-instead-of-failing.md) | Partial matches warn instead of failing | 2026-12-15 |
| [12](0012-get-cafresourcename-calls-new-cafresourcename-directly.md) | `Get-CafResourceName` calls `New-CafResourceName` directly for each object | 2026-12-15 |
| [13](0013-names-arent-generated-where-a-convention-cant-apply.md) | Names aren't generated where a convention can't apply | 2026-12-15 |
| [14](0014-seeded-suffixes-come-from-a-hash-of-the-seed-and-the-name.md) | Seeded suffixes come from a hash of the seed and the name | 2026-12-18 |
| [15](0015-changes-that-need-a-decision-go-to-an-issue.md) | Data changes that need a decision go to an issue | 2026-12-22 |

## Adding a record

Add a record when a change makes a decision that's hard to reverse or that a future contributor would otherwise question: a new data source, a change to what's covered by the versioning rules, a new dependency, or a different approach to a known problem.

1. Copy the layout of an existing record into `NNNN-short-title.md`, numbered one after the last.
2. Fill in **Status** (`Proposed`, `Accepted`, or `Superseded by [N](...)`), **Date**, **Context**, **Decision** and **Consequences**.
3. Add it to the table above, and submit it in the same pull request as the change it describes.

Don't rewrite an accepted record when a decision changes. Write a new one, and mark the old one `Superseded by` the new one.

These records live in `docs/adr`, not `Documentation`: the build deletes and regenerates `Documentation` from the commands' help on every run.
