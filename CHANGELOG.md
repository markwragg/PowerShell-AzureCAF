# Change Log

## Unreleased

* [Breaking] 0.9.1 changed the CAF abbreviation for a Log Analytics dedicated cluster (`Microsoft.OperationalInsights/clusters`) from `opic` to `lac`, without a changelog entry, so names generated for it changed (e.g. `contoso-opic` became `contoso-lac`) and `-Alias opic` stopped working. `opic` was never an official abbreviation - the module coined it when Microsoft's [CAF resource abbreviations guide](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-abbreviations) had no entry for this resource type, and Microsoft has since published `lac`. `-Alias opic` works again from this release (see below). Log Analytics cluster names must be at least 4 characters, so a name made of just the 3-character `lac` slug (no `-Prefix`/`-Suffix`/`-Region`) fails validation, where `opic` on its own passed.
* [Breaking] The abbreviation for Spain Central (`spaincentral`) is now `spc`, Microsoft's geo-code for it, instead of `esc`, so names generated with `-Region spaincentral` change (e.g. `contoso-vm-esc` becomes `contoso-vm-spc`). `-Region esc` still works: it resolves to Spain Central with a warning naming `spc` (see below).
* `-Region` (on `New-CafResourceName`/`Get-CafResourceName`/`Get-CafRegion`/`New-CafNamingConvention`) still resolves an abbreviation a region used in an earlier release, such as `-Region esc`, and writes a warning naming the current abbreviation. Like resource types, previous region abbreviations are stored in an optional `PreviousSlugs` array in `regionDefinition.json`, only match exactly and never take priority over a current region name or abbreviation.
* `-Alias` (on `New-CafResourceName`/`Get-CafResourceName`/`Test-CafResourceName`/`Get-CafResourceType`) still resolves an abbreviation a resource type used in an earlier release, such as `-Alias opic`, and writes a warning naming the current abbreviation to switch to. Generated names always use the current abbreviation. Previous abbreviations are stored in a new optional `PreviousSlugs` array in `resourceDefinition.json`, only match exactly (never as a substring), and never take priority over another resource type's current abbreviation.
* `New-CafResourceName`/`Get-CafResourceName`/`Test-CafResourceName` (and `New-CafNamingConvention`'s `-Region`) now warn when a `-ResourceType`, `-Resource`, `-TerraformResourceType`, `-Alias` or `-Region` value only matched part of a value, naming the full value to use. A partial value keeps working only while it matches one entry, and a release that adds resource types or regions can break it: `-ResourceType KeyVault`, used in this module's own help examples, already fails because it also matches `Microsoft.KeyVault/managedHSMs`. The examples now use full values. `Get-CafResourceType` and `Get-CafRegion` are for searching, so they still match partially without a warning.
* [Fix] Piping `Get-CafResourceType` into `New-CafResourceName`/`Get-CafResourceName`/`Test-CafResourceName` failed with a parameter binding error for most resource types: any whose `TerraformResourceType` was `$null` or held more than one value (e.g. a virtual machine's Linux and Windows variants). `-TerraformResourceType` now takes several values (an entry matches if any of them does), and it ignores empty values. It also splits values joined with `; `, so a CSV written by `Export-CafResourceType` can be imported and piped back in. Empty `ResourceType`, `Alias`, `Resource` and `TerraformResourceType` cells in an `Import-Csv` row are now treated as not given instead of failing the row.
* Added a [Versioning](README.md#versioning) section to the README, which sets out what each kind of release can contain from 1.0.0, including changes to the resource type and region data: a changed abbreviation is a major release, and only full values are covered by it. CONTRIBUTING.md now says how to pick the version when deploying.
* Added the Saudi Arabia East region (`saudiarabiaeast`), with the abbreviation `sae`. Microsoft hasn't published a geo-code for it yet and jlaundry.nz has none either, so it follows the style of the other newer regions (the country's ISO code plus the first letter of the direction, like `qac` for Qatar Central). Microsoft lists no paired region for it.
* The module manifest now requires PowerShell 5.1 (previously 5.0, which CI never tested), declares `CompatiblePSEditions` `Desktop` and `Core`, no longer exports variables (`VariablesToExport = @()`) and points `IconUri` at the `main` branch, so the PowerShell Gallery icon displays again.
* [Build] Added a [Refresh definitions](.github/workflows/refresh-definitions.yml) GitHub Actions workflow that runs weekly (or on demand), applies mechanical updates to `resourceDefinition.json` and `regionDefinition.json` from their upstream sources, and opens or updates a pull request with the drift reports in its description.
* [Build] Added `Build/Update-RegionDefinition.ps1`, which compares `regionDefinition.json` with Microsoft's list of Azure regions and Microsoft's region geo-codes (from the Azure Verified Modules regions module and the Azure Backup docs), falling back to jlaundry.nz's region abbreviations where Microsoft has no code. With `-AutoApply` it adds new regions that have an unused upstream abbreviation and updates display names and paired regions. It never changes an existing region's abbreviation.
* [Build] `Build/Update-ResourceDefinition.ps1 -AutoApply` no longer applies upstream slug changes, since they change generated names; they're only reported, with a reminder to record the old slug in `PreviousSlugs`. New entries it adds now include `TerraformResourceType` (as `null`) so they match the rest of the file.
* [Build] The Build workflow no longer runs `Update-ResourceDefinition.ps1 -AutoApply` and commits the result straight to `main` on every push - that's how the `opic` -> `lac` change reached 0.9.1 unreviewed. Data updates now only arrive through the weekly Refresh definitions pull request.

## [0.9.1] - 2026-12-12

* [Fix] `New-CafResourceName`/`Get-CafResourceName` no longer leak values between piped objects. A property bound from one object (e.g. `InstanceNumber`, `Suffix` or `Region`) was still treated as explicitly passed for a later object that lacked it - giving that object an instance number of `000`, or skipping the `-ConventionPath` file's default for it - and a row with an empty `Region` (e.g. from `Import-Csv`) inherited the previous row's region abbreviation.
* [Fix] `New-CafResourceName`/`Get-CafResourceName` no longer leave a trailing separator where a too-long name is trimmed, which previously produced a doubled separator before the instance number/random suffix (e.g. `name--001`) or an error for resource types whose names can't end in one.
* [Fix] Data Lake Store accounts, Azure Data Explorer clusters and Power BI Embedded capacities are now flagged as lowercase-only, so `New-CafResourceName`/`Get-CafResourceName` lowercase their names instead of returning a mixed-case name Azure (and `Test-CafResourceName`) rejects. The generated name is now also validated case-sensitively, the same way `Test-CafResourceName` does.
* [Fix] An `InstanceNumberPadding` of `0` in a `-ConventionPath` file now errors like any other out-of-range value, rather than being silently ignored.
* Resource type and region lookups are faster (roughly twice as fast when generating names for many piped objects).

## [0.9.0] - 2026-11-12

* `Get-CafResourceType`/`New-CafResourceName`/`Get-CafResourceName`/`Test-CafResourceName` now accept a `-TerraformResourceType` parameter (alias `-Tf`) that identifies a resource type by its Terraform `azurerm_*` resource type (e.g. `-TerraformResourceType azurerm_storage_account`) instead of its ARM type, CAF alias or friendly name - resolved the same way as the existing identifiers, including tab completion and `-Resource` disambiguation. The `TerraformResourceType` field is usually a single string, but an array for the handful of resource types with more than one current real `azurerm` equivalent (e.g. `azurerm_linux_virtual_machine`/`azurerm_windows_virtual_machine` for a virtual machine, or the Linux/Windows/flex-consumption function app resources) - any one of them resolves the row; it's `$null` for types Terraform doesn't model distinctly. `Export-CafResourceType` and the objects returned by `New-CafResourceName`/`Test-CafResourceName` now include this field alongside `ResourceType`/`Resource`/`Slug`, joined with `; ` in the CSV/Markdown export when it's an array.

## [0.8.0] - 2026-11-10

* `New-CafResourceName`/`Get-CafResourceName` now accept a `-Casing` parameter (`New-CafNamingConvention` gained a matching default) that re-cases every segment of the generated name - `-Prefix`/`-Suffix`, the resource type's own slug and a resolved `-Region` abbreviation: `'Lower'`, `'Upper'` or `'Title'` (e.g. `-Prefix 'contoso'` with `-Casing Upper` becomes `'CONTOSO-VM'` for a VM), or the default `'None'` to leave everything as given. The `Slug` property on `New-CafResourceName`'s returned object always reports the canonical lowercase CAF abbreviation regardless of `-Casing`, and a resource type that requires an all-lowercase name still overrides it.
* `New-CafResourceName`/`Get-CafResourceName`/`Test-CafResourceName` - `-Alias` can now also disambiguate an ambiguous `-ResourceType` match, the same way `-Resource` already does (e.g. `-ResourceType Microsoft.Web/sites -Alias func` resolves to the function app instead of erroring as ambiguous). Previously `-Alias` was silently ignored whenever `-ResourceType` was also specified; a conflicting `-Alias` now errors instead of being dropped.

## [0.7.7] - 2026-11-08

* `New-CafResourceName`/`Get-CafResourceName`'s `-InstanceNumber`/`-InstanceNumberPadding` parameters (and `New-CafNamingConvention`'s `-InstanceNumberPadding`) now also accept `-In`/`-Inp` as shorter aliases.

## [0.7.6] - 2026-11-07

* `New-CafResourceName`/`Get-CafResourceName`'s `-RandomSuffixLength`/`-RandomSuffixSeed` parameters (and `New-CafNamingConvention`'s `-RandomSuffixLength`) now also accept `-Rsl`/`-Rss` as shorter aliases.

## [0.7.5] - 2026-11-02

* [Fix] `New-CafResourceName`/`Get-CafResourceName` now honor a `-ConventionPath` file that saves `Separator` as an empty string (i.e. "no separator" as an org-wide default) - it was previously ignored in favor of the `-Separator` default of `'-'`, since the empty string read back from the file was treated as falsy instead of as an explicitly-set value.

## [0.7.0] - 2026-11-02

* [Fix] Reverted the 0.5.0 change to `-Region` ordering: it's now inserted after any `-Suffix` again (instead of before it), so `-Suffix` always comes right after the resource type's slug, with `-Region` and then an instance number following after.

## [0.6.0] - 2026-11-02

* [Breaking] Added `New-CafResourceName`, which does the same name generation as `Get-CafResourceName` but always returns the `Name`/`ResourceType`/`Resource`/`Slug`/`InstanceNumber`/`RandomSuffix` object (previously `Get-CafResourceName -AsObject`). `Get-CafResourceName` is now a thin wrapper around it that always returns just the `Name` string - its `-AsObject` switch has been removed, since `New-CafResourceName` covers that case directly.

## [0.5.0] - 2026-11-01

* [Fix] `Get-CafResourceName`'s `-Region` segment is now inserted after the resource type's slug but before any `-Suffix`, instead of after it, so `-Suffix` is always the last segment (aside from an instance number) as users of CAF naming conventions expect.
* Added 41 resource types that are on Microsoft's current CAF abbreviation guide but were missing from `resourceDefinition.json` (Fabric Capacity, Azure Managed Grafana, Key Vault Managed HSM, Managed DevOps Pools, the Azure Arc and Azure Enclave families, and others) - naming rules researched from the ARM template reference docs, since none of them are yet listed on Microsoft's naming-rules guide. `Microsoft.Web/hostingEnvironments` and `Microsoft.Network/virtualHubs` now also resolve a second, equally valid `-Resource` (`Hosting environment` and `Route server` respectively) alongside their existing entry - disambiguate with `-Resource` if you use either ARM type with `-ResourceType` alone. A "VM storage account" entry for the same ARM type as the existing `Storage account` was deliberately **not** added despite appearing on Microsoft's guide: it shares identical naming rules with the existing entry (the two are only distinguished by abbreviation, 'stvm' vs 'st'), so adding it would only have made every existing `-ResourceType Microsoft.Storage/storageAccounts` caller suddenly ambiguous for no behavioral benefit.
* [Fix] `Get-CafResourceType`/`Get-CafResourceName`/`Test-CafResourceName`/`New-CafNamingConvention` - four `InvalidCharsRegex` values in `resourceDefinition.json` (Resource group, Event Grid topic, Azure Monitor action group, Recovery Services vault) had stray literal backtick characters baked into the pattern, which silently disabled character-cleaning for `-Prefix`/`-Suffix` on those resource types.
* [Fix] Removed three duplicate `resourceDefinition.json` entries (Backup vault, Template spec, Storage Sync Service) that were stale-wording copies of an existing entry for the same ARM type and slug, left behind by an earlier rename on Microsoft's abbreviation guide.

## [0.4.0] - 2026-11-01

* Fixes previous issue with the module that stopped most cmdlets working due to code in the PSM1 file not being combined into the final module. These now exist in `_Initialize.ps1` (and `resourceDefinition.json`/`regionDefinition.json` alongside it) under `/Private`, so they're included automatically whenever files under `/Public` or `/Private` are combined.

## [0.3.1] - 2026-11-01

* `Get-CafRegion` now also returns `PairedRegion`, the region's Azure-paired region (`$null` if it doesn't have one), sourced from Microsoft's official [list of Azure regions](https://learn.microsoft.com/en-us/azure/reliability/regions-list) - informational only, `Get-CafResourceName`'s `-Region` doesn't resolve against it.

## [0.3.0] - 2026-11-01

* Validated `regionDefinition.json` against Microsoft's official [list of Azure regions](https://learn.microsoft.com/en-us/azure/reliability/regions-list): removed entries that don't appear there (`Brazil US`, the retired classic `Germany Central`/`Germany Northeast`, `Jio India Central`/`Jio India West`, `Malaysia South`, `Sweden South`) and added `India South Central`, `Southeast Asia 3` and `Taiwan North`, which it lists but the original data source predated.
* `Get-CafResourceName`'s `-Region` parameter (and `Get-CafRegion`'s `-Region`) now also accepts the slug itself (e.g. `-Region eus`), matched exactly rather than as a substring, so passing through a value already known to be valid is a no-op instead of an error.
* [Breaking] `New-CafResourceNamingConvention` has been renamed to `New-CafNamingConvention`.
* `New-CafNamingConvention` supports a `-Region` default, resolved and saved as its ARM region name (so an unrecognized value is caught at save time, not on every later call) - consumed by `Get-CafResourceName -ConventionPath` the same way `-Prefix`/`-Suffix`/etc. already are.

## [0.2.0] - 2026-11-01

* Added a `-Region` parameter to `Get-CafResourceName` to add a region short-code after the suffix, based on specifying the full region name or display name.
* Added `Get-CafRegion`, a local/offline lookup of the abbreviation `Get-CafResourceName`'s new `-Region` parameter resolves an Azure region to (e.g. `eastus` -> `eus`, appended after any `-Suffix`), covering 77 regions.
* Expanded `resourceDefinition.json` from 127 to 239 resource types, adding coverage for services such as Azure Cache for Redis, Azure NetApp Files, Azure AI Foundry/Cognitive Services kind variants, load balancers, private endpoints, DNS zones, backup vaults, and the Operator Nexus (`NetworkCloud/*`) family.

## [0.1.0] - 2026-10-31

* [Breaking] `Get-CafResourceName` `-Seed` parameter has been renamed to `-ResourceSuffixSeed`.
* `Get-CafResourceName` supports `-Count` to generate several sequential instance numbers in one call (e.g. `-Count 3` produces `-001`, `-002`, `-003`), starting from `-InstanceNumber` if specified, otherwise `1`. Each generated name gets its own random suffix when `-RandomSuffixLength` is also used.
* `Get-CafResourceName` supports `-AsObject`, returning a `Name`/`ResourceType`/`Resource`/`Slug`/`InstanceNumber`/`RandomSuffix` object instead of a bare string - useful for telling results apart when batch-generating across resource types and/or `-Count`, or for exporting alongside the values that produced each name.

## [0.0.1] - 2026-10-31

* Added `Get-CafResourceName`, generating Azure resource names from their real ARM resource type (e.g. `Microsoft.Compute/virtualMachines`) using the Cloud Adoption Framework recommended abbreviation, with optional zero-padded instance number and random-character (`-RandomSuffixLength`, always lowercase) suffixes for instance differentiation and globally-unique naming scenarios. Pass `-Seed` to make the random suffix reproducible, for idempotent name generation.
* Added `Get-CafResourceType`, a local/offline lookup of the CAF naming rules (abbreviation, scope, length, casing) for a given resource type.
* Added `Test-CafResourceName`, validating an existing name against a resource type's naming rules, returning a pass/fail breakdown, a plain-English `Reason` when invalid, or an overall `$true`/`$false` with `-Quiet`.
* Added `New-CafResourceNamingConvention`, saving a reusable set of `-Prefix`/`-Suffix`/`-Separator`/`-InstanceNumberPadding`/`-RandomSuffixLength` defaults to a JSON file, so an organization's naming convention doesn't need to be retyped on every call - consumed by `Get-CafResourceName -ConventionPath`, with anything also specified explicitly still taking precedence.
* Added `Export-CafResourceType`, writing the known resource types to a CSV or Markdown reference file (format chosen from `-Path`'s extension), for sharing outside PowerShell.
* `Get-CafResourceName` accepts pipeline input by property name on all of its parameters, so a list of resource specs (e.g. from `Import-Csv`) can be batch-generated in one call. Added `-Verbose` tracing of the length-budget reasoning (reserved segments, trimming decisions) behind a result.
* `-ResourceType` and `-Resource` match as a substring by default (falling back from an exact match), so the full ARM type doesn't need to be typed out. An `-Alias` parameter (aliased `-Slug`) is also available as a shorter alternative to `-ResourceType` on all cmdlets, including `Get-CafResourceType` itself (previously just `-Slug`). On `Get-CafResourceName`/`Test-CafResourceName`, `-Resource` can now also be used on its own to identify the resource - every friendly name in the data is unique, so e.g. `-Resource 'Key vault'` resolves without needing `-ResourceType`/`-Alias` at all; `-ResourceType` takes precedence if more than one of the three happens to be specified (e.g. by piping in an object with all three properties).
* Tab completion for `-ResourceType`/`-Alias`/`-Resource` is registered in the module file itself rather than via the `[ArgumentCompleter(...)]` parameter attribute, since an attribute-scriptblock isn't bound to the module's session state and silently failed to see the module's private functions (falling back to file-path completion). The `-Resource` completer narrows its suggestions to whichever `-ResourceType`/`-Alias` has already been typed on the line.
* Added `AzureCAF/resourceDefinition.json`, a curated data set of CAF naming rules keyed by ARM resource type, and `Build/Update-ResourceDefinition.ps1` to report on upstream changes to maintain it over time.
