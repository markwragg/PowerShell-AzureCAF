# 14. Seeded suffixes come from a hash of the seed and the name

- **Status:** Accepted
- **Date:** 2026-12-18
- **Recorded:** 2026-12-18

## Context

`-RandomSuffixLength` appends random characters so that a globally unique name, such as a storage account's, doesn't collide with one that already exists. `-RandomSuffixSeed` makes the suffix reproducible, so a script that's run again generates the same names.

Until 0.11.0 the seed was an `[int]` passed straight to `[System.Random]::new($Seed)`. That had two problems:

- **The suffix depended only on the seed.** A storage account and a key vault generated with the same seed got the same suffix, as did two storage accounts with different prefixes. The README said seeded suffixes were unique per resource, and the obvious way to use the parameter, one seed per deployment, gave every resource in that deployment the same suffix.
- **The output depended on how `System.Random` works internally.** .NET documents that the sequence a seed produces isn't guaranteed to stay the same between .NET versions. It matched between Windows PowerShell 5.1 and PowerShell 7.7, but no test pinned a value, so a change would have gone unnoticed. From 1.0.0, generated names are part of the version contract ([ADR 10](0010-generated-names-are-part-of-the-version-contract.md)), and that would have included a dependency the module doesn't control.

Fixing either changes every seeded name, so it had to happen before 1.0.0.

Alternatives considered:

- **Seed `System.Random` with a hash of the seed and the name.** That fixes the first problem but not the second.
- **Ask callers to put something unique in the seed**, such as the resource type. It's easy to get wrong, and the README already promised uniqueness per resource.
- **Leave out the rest of the name and hash only the seed and resource type.** Two storage accounts in one deployment, with different suffixes or instance numbers, would still collide.

## Decision

- A seeded suffix is built from a SHA-256 hash of the seed, the ARM resource type, the resource's friendly name and the generated name so far (lowercased), including its instance number, joined with newlines. The hash is read as one unsigned number and written out in base 36 (`a-z0-9`), as many characters as `-RandomSuffixLength` asks for.
- `-RandomSuffixSeed` is a `[string]`, so a resource group or subscription ID can be passed, like Bicep's `uniqueString()`. A number gives the same result as the same number written as a string. An empty value counts as not given.
- The name is lowercased before hashing, so `-Casing` doesn't change the suffix.
- Unseeded suffixes still come from `System.Random`, since they aren't meant to be reproducible.
- Tests pin known seeded names, so a change to the hashing, or a platform that hashes differently, fails the build.

## Consequences

- Every seeded name generated before this change is different now. That's acceptable before 1.0.0, and the changelog marks it `[Breaking]`.
- One seed can be shared by a whole deployment, and each resource and each `-Count` instance still gets its own suffix.
- Seeded names are the same on every platform and PowerShell edition, so from 1.0.0 they're covered by ADR 10 like any other generated name. Changing what goes into the hash, or the hash itself, would be a major change.
- Changing any other part of the name, such as a prefix, the separator or the region, changes the suffix too. A seeded suffix identifies the whole name, not just the seed.
- `New-CafNamingConvention` still doesn't save a seed. Everyone using the same convention file and generating the same name would get the same suffix, which defeats its purpose.
