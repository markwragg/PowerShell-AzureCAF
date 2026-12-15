# Contributing

## Guidelines

Contributions to this module are welcomed. Please consider the following guidance when making a contribution:

- Create an Issue for any features/bugs/questions and (if you submit a code change) reference this via your Pull Request.
- In general, this repository follows the guidance in the PowerShell Best Practices and Style Guide here: https://github.com/PoshCode/PowerShellPracticeAndStyle. In particular:
  - Use full cmdlet names
  - Be consistent with the existing code layout style (this is Stroustrup and its the default behaviour of the code auto-formatter for PowerShell in VSCode which I encourage you to use).
  - Function names should follow the Verb-Noun structure (even Private functions).
- Where possible please create a Pester test to cover any code changes you make and/or modify existing tests.
- If your change makes a significant design decision, add an architecture decision record to [docs/adr](docs/adr/README.md) in the same pull request.
- Please ensure you update the comment-based help text for any new parameters you add as well as add new examples where it may be useful.

## Deployment

This module uses GitHub Actions for CI/CD (see [.github/workflows/build.yml](.github/workflows/build.yml)). When a version of the code is ready for deployment, the following change needs to be committed in order for a new version to be deployed to the PowerShell Gallery:

- Update [CHANGELOG.md](CHANGELOG.md) to have a new section, titled `## !Deploy` followed by a list of changes for the new version.

Pick the version using the rules in the [README's Versioning section](README.md#versioning). A bare `## !Deploy` releases the next patch version, so a minor or major release must name its version in the heading, e.g. `## !Deploy 1.1.0`. Changes to `resourceDefinition.json` and `regionDefinition.json` count too:

- **Major**: an abbreviation change for an existing entry (also add the old abbreviation to the entry's `PreviousSlugs` and mark the changelog line `[Breaking]`), a naming rule change that changes a name that was valid before, or a removed entry.
- **Minor**: new entries, such as those the weekly Refresh definitions pull request adds.
- **Patch**: display name, paired region and documentation corrections, and naming rule fixes that only change names Azure would have rejected.

As part of the CI/CD pipeline the CHANGELOG.md file will then be automatically updated with the date and version of the module deployed, replacing the `!Deploy` text.

Note deployments only occur from the Main branch.
