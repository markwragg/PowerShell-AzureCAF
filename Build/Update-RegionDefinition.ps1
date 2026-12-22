<#
.SYNOPSIS
    Reports on how regionDefinition.json has drifted from Microsoft's published list of Azure regions
    and Microsoft's region geo-codes, so a maintainer can keep the module's region coverage current.
.DESCRIPTION
    regionDefinition.json is a curated, static data file. Region names, existence and pairings come
    from Microsoft's "Azure regions list" page. Slugs come from Microsoft's region geo-codes - the
    short codes Microsoft uses in Azure Backup and private DNS zone names - taken from two sources,
    in order of preference:

    1. The Azure Verified Modules regions utility module (Azure/terraform-azurerm-avm-utl-regions),
       which Microsoft generates from its internal geo-code mapping and keeps more up to date. Keyed
       by programmatic region name.
    2. The "Geo-code mapping" page in the Azure Backup docs on Microsoft Learn, which also covers the
       US Government and China clouds. Keyed by display name.

    Regions neither Microsoft source has a code for fall back to jlaundry.nz's Azure region
    abbreviations table (its "Short Name (CAF)" column), which also covers the remaining sovereign
    regions; a few regions have a slug coined by hand. This script finds out *what's changed* since
    the file was last curated:

    - Flags public regions on the Microsoft Learn regions list that aren't in regionDefinition.json
      yet ("new"), with the abbreviation and source to use, or flags that one needs coining by hand.
    - Flags display name and paired region changes for existing entries, taken from Microsoft Learn.
    - Flags existing entries whose slug isn't one of Microsoft's geo-codes for that region (or, where
      Microsoft has none, differs from jlaundry.nz's). These are only ever reported: changing a
      region's slug changes every resource name generated with it.
    - Flags sovereign cloud regions on jlaundry.nz that aren't in regionDefinition.json yet.
    - Flags regionDefinition.json entries that appear in none of the sources ("removed/renamed" -
      needs human review). Regions that only the abbreviation sources list are deliberately never
      treated as new public regions, since several of them are retired, access-restricted or not yet
      generally available (see the README).

    By default regionDefinition.json is never modified. Pass -AutoApply to have it apply the subset
    of changes that are mechanical and don't require human judgement: new public regions that have
    an abbreviation (as long as it doesn't collide with an existing slug), and display name / paired
    region changes for existing entries.
.PARAMETER Path
    Path to the regionDefinition.json file to report on (and, with -AutoApply, update). Defaults to
    the module's own copy at AzureCAF/Private/regionDefinition.json.
.PARAMETER AutoApply
    Apply new regions with a known, non-colliding abbreviation, and display name / paired region
    changes, directly to -Path. Everything else is still left for manual review.
.PARAMETER ReportPath
    Optional path to also write the report to as a text file, in addition to the console.
.PARAMETER ReviewPath
    Optional path to also write a Markdown list of just the items that need a person to decide on
    them: everything that -AutoApply doesn't apply. Written even when there are none, so a missing file
    means the script didn't finish. The Refresh definitions workflow passes it to
    Update-ReviewIssue.ps1.
.EXAMPLE
    ./Build/Update-RegionDefinition.ps1

    Reports on new/changed/removed regions compared to Microsoft's sources and jlaundry.nz.
.EXAMPLE
    ./Build/Update-RegionDefinition.ps1 -AutoApply -ReportPath ./region-drift-report.txt

    Also writes the mechanical subset of changes back to regionDefinition.json, and saves the report
    to a file.
#>
[CmdletBinding()]
param(
    [string]
    $Path = (Join-Path $PSScriptRoot '..\AzureCAF\Private\regionDefinition.json'),

    [switch]
    $AutoApply,

    [string]
    $ReportPath,

    [string]
    $ReviewPath
)

. (Join-Path $PSScriptRoot 'DriftReport.ps1')

$RegionsListUrl = 'https://learn.microsoft.com/en-us/azure/reliability/regions-list'
$AvmGeoCodesUrl = 'https://raw.githubusercontent.com/Azure/terraform-azurerm-avm-utl-regions/main/locals.geo.codes.tf.json'
$LearnGeoCodesUrl = 'https://learn.microsoft.com/en-us/azure/backup/scripts/geo-code-list'
$AbbreviationsUrl = 'https://www.jlaundry.nz/2022/azure_region_abbreviations/'

# Regions the abbreviation sources list that were deliberately left out of regionDefinition.json
# because they're retired or not generally available (see the README) - excluded so they aren't
# re-reported every run.
$ExcludedRegions = @(
    'brazilus'
    'germanycentral'
    'germanynortheast'
    'jioindiacentral'
    'jioindiawest'
    'malaysiasouth'
    'swedensouth'
)

function Get-HtmlTableRow {
    <#
    .SYNOPSIS
        Returns every data row of every <table> in an HTML document as a hashtable keyed by the
        table's header text, so callers look columns up by name rather than by position.
    #>
    param(
        [string]$Html
    )

    $ConvertCell = {
        param($CellHtml)
        [System.Net.WebUtility]::HtmlDecode(($CellHtml -replace '<[^>]+>', '')).Trim()
    }

    foreach ($table in [regex]::Matches($Html, '(?s)<table[^>]*>.*?</table>')) {
        $headers = @([regex]::Matches($table.Value, '(?s)<th[^>]*>(.*?)</th>') | ForEach-Object { & $ConvertCell $_.Groups[1].Value })

        foreach ($row in [regex]::Matches($table.Value, '(?s)<tr[^>]*>(.*?)</tr>')) {
            $cells = @([regex]::Matches($row.Groups[1].Value, '(?s)<td[^>]*>(.*?)</td>'))
            if ($cells.Count -eq 0) { continue }

            if ($cells.Count -ne $headers.Count) {
                Write-Warning "Skipping a row that didn't parse into $($headers.Count) columns: $($row.Value)"
                continue
            }

            $record = @{}
            for ($i = 0; $i -lt $headers.Count; $i++) {
                $record[$headers[$i]] = & $ConvertCell $cells[$i].Groups[1].Value
            }
            $record
        }
    }
}

function ConvertTo-RegionKey {
    <#
    .SYNOPSIS
        Normalizes a programmatic region name or display name (e.g. 'USGov Virginia') to a lowercase,
        alphanumeric-only key, so the two can be matched against each other.
    #>
    param(
        [string]$Name
    )

    ($Name -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
}

# --- Microsoft Learn regions list: region existence, display names and pairings ---

Write-Output "Fetching $RegionsListUrl ..."
$learnRows = @(Get-HtmlTableRow -Html (Invoke-WebRequest -Uri $RegionsListUrl -UseBasicParsing).Content |
        Where-Object { $_['Programmatic name'] })

# The page repeats regions across several per-geography tables, so de-duplicate on programmatic name.
$learnByRegion = [ordered]@{}
foreach ($row in $learnRows) {
    $region = $row['Programmatic name'].ToLowerInvariant()
    if (-not $learnByRegion.Contains($region)) {
        $learnByRegion[$region] = $row
    }
}

if ($learnByRegion.Count -eq 0) {
    throw "Couldn't parse any regions from $RegionsListUrl - the page layout may have changed."
}
Write-Output "Parsed $($learnByRegion.Count) regions.`n"

$learnRegionByDisplayName = @{}
foreach ($region in $learnByRegion.Keys) {
    $learnRegionByDisplayName[$learnByRegion[$region]['Region']] = $region
}

# --- Microsoft geo-codes: AVM regions module (preferred) and the Azure Backup docs page ---

Write-Output "Fetching $AvmGeoCodesUrl ..."
$avmGeoCodes = (Invoke-RestMethod -Uri $AvmGeoCodesUrl -UseBasicParsing).locals.geo_codes_by_name
$avmCodeByRegion = @{}
foreach ($property in $avmGeoCodes.PSObject.Properties) {
    $avmCodeByRegion[$property.Name.ToLowerInvariant()] = $property.Value.ToLowerInvariant()
}

if ($avmCodeByRegion.Count -eq 0) {
    throw "Couldn't parse any geo-codes from $AvmGeoCodesUrl - the file layout may have changed."
}
Write-Output "Parsed $($avmCodeByRegion.Count) geo-codes.`n"

Write-Output "Fetching $LearnGeoCodesUrl ..."
$learnGeoCodeHtml = [System.Net.WebUtility]::HtmlDecode((Invoke-WebRequest -Uri $LearnGeoCodesUrl -UseBasicParsing).Content)

# The page has the odd duplicate display name with different codes (e.g. China East 2), so every code
# for a region is kept - a current slug matching any of them isn't flagged.
$learnCodesByKey = @{}
foreach ($match in [regex]::Matches($learnGeoCodeHtml, 'GeoCode="(?<Code>[^"]+)"\s+RegionName="(?<Name>[^"]+)"')) {
    $key = ConvertTo-RegionKey $match.Groups['Name'].Value
    if (-not $learnCodesByKey.ContainsKey($key)) {
        $learnCodesByKey[$key] = [System.Collections.Generic.List[string]]::new()
    }
    $code = $match.Groups['Code'].Value.ToLowerInvariant()
    if (-not $learnCodesByKey[$key].Contains($code)) {
        $learnCodesByKey[$key].Add($code)
    }
}

if ($learnCodesByKey.Count -eq 0) {
    throw "Couldn't parse any geo-codes from $LearnGeoCodesUrl - the page layout may have changed."
}
Write-Output "Parsed $($learnCodesByKey.Count) geo-codes.`n"

# --- jlaundry.nz: fallback abbreviations, and sovereign cloud regions ---

Write-Output "Fetching $AbbreviationsUrl ..."
$abbreviationRows = @(Get-HtmlTableRow -Html (Invoke-WebRequest -Uri $AbbreviationsUrl -UseBasicParsing).Content |
        Where-Object { $_['Azure Region (name)'] })

$abbreviationByRegion = @{}
foreach ($row in $abbreviationRows) {
    $abbreviationByRegion[$row['Azure Region (name)'].ToLowerInvariant()] = $row
}

if ($abbreviationByRegion.Count -eq 0) {
    throw "Couldn't parse any regions from $AbbreviationsUrl - the page layout may have changed."
}
Write-Output "Parsed $($abbreviationByRegion.Count) region abbreviations.`n"

function Get-RegionAbbreviation {
    <#
    .SYNOPSIS
        Returns every known abbreviation for a region as Code/Source pairs, most preferred first:
        Microsoft's geo-codes (AVM, then the Azure Backup docs), then jlaundry.nz if Microsoft has
        none.
    #>
    param(
        [string]$Region,
        [string]$DisplayName
    )

    $found = [System.Collections.Generic.List[object]]::new()
    $AddCode = {
        param($Code, $Source)
        if ($Code -and -not ($found | Where-Object Code -EQ $Code)) {
            $found.Add([pscustomobject]@{ Code = $Code; Source = $Source; Official = $Source -ne 'jlaundry.nz' })
        }
    }

    & $AddCode $avmCodeByRegion[$Region] 'Microsoft (AVM)'

    foreach ($key in @((ConvertTo-RegionKey $Region), (ConvertTo-RegionKey $DisplayName)) | Select-Object -Unique) {
        foreach ($code in $learnCodesByKey[$key]) {
            & $AddCode $code 'Microsoft (Azure Backup docs)'
        }
    }

    if ($found.Count -eq 0) {
        $row = $abbreviationByRegion[$Region]
        if ($row) {
            & $AddCode $row['Short Name (CAF)'] 'jlaundry.nz'
        }
    }

    $found
}

# --- Compare ---

# ForEach-Object unrolls the array, which Windows PowerShell's ConvertFrom-Json emits as one object.
$existing = @(Get-Content -Path $Path -Raw | ConvertFrom-Json | ForEach-Object { $_ })
$existingByRegion = @{}
$existingSlugs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($e in $existing) {
    $existingByRegion[$e.Region] = $e
    [void]$existingSlugs.Add($e.Slug)
    # A retired slug still resolves via PreviousSlugs, so it can't be handed to a new region.
    foreach ($previousSlug in @($e.PreviousSlugs | Where-Object { $_ })) {
        [void]$existingSlugs.Add($previousSlug)
    }
}

$newWithSlug = [System.Collections.Generic.List[object]]::new()
$newNoSlug = [System.Collections.Generic.List[object]]::new()
$newSlugCollision = [System.Collections.Generic.List[object]]::new()
$displayNameChanged = [System.Collections.Generic.List[object]]::new()
$pairedRegionChanged = [System.Collections.Generic.List[object]]::new()
$unmappedPairedRegion = [System.Collections.Generic.List[object]]::new()
$slugDiffers = [System.Collections.Generic.List[object]]::new()

foreach ($region in $learnByRegion.Keys) {
    $row = $learnByRegion[$region]
    $displayName = $row['Region']

    $pairedRegion = $null
    $pairedDisplayName = $row['Paired region']
    if ($pairedDisplayName -and $pairedDisplayName -ne 'N/A') {
        $pairedRegion = $learnRegionByDisplayName[$pairedDisplayName]
    }

    # Some regions pair with an access-restricted region that isn't itself on the list (e.g. Sweden
    # Central -> Sweden South); those are stored as $null. Only flag one if it contradicts a stored
    # pairing, and leave the stored value alone rather than guess.
    $pairingUnresolved = $pairedDisplayName -and $pairedDisplayName -ne 'N/A' -and -not $pairedRegion
    if ($pairingUnresolved -and $existingByRegion[$region].PairedRegion) {
        $unmappedPairedRegion.Add([pscustomobject]@{ Region = $region; PairedDisplayName = $pairedDisplayName; Current = $existingByRegion[$region].PairedRegion })
    }

    $match = $existingByRegion[$region]
    if (-not $match) {
        $preferred = @(Get-RegionAbbreviation -Region $region -DisplayName $displayName)[0]
        $candidate = [pscustomobject]@{ Region = $region; DisplayName = $displayName; Slug = $preferred.Code; Source = $preferred.Source; PairedRegion = $pairedRegion }
        if (-not $preferred) {
            $newNoSlug.Add($candidate)
        }
        elseif ($existingSlugs.Contains($preferred.Code)) {
            $newSlugCollision.Add($candidate)
        }
        else {
            $newWithSlug.Add($candidate)
            [void]$existingSlugs.Add($preferred.Code)
        }
        continue
    }

    if ($match.DisplayName -cne $displayName) {
        $displayNameChanged.Add([pscustomobject]@{ Region = $region; Old = $match.DisplayName; New = $displayName })
    }

    if (-not $pairingUnresolved -and $match.PairedRegion -ne $pairedRegion) {
        $pairedRegionChanged.Add([pscustomobject]@{ Region = $region; Old = $match.PairedRegion; New = $pairedRegion })
    }
}

# Every existing entry (public or sovereign) is checked against the abbreviation sources.
foreach ($e in $existing) {
    $abbreviations = @(Get-RegionAbbreviation -Region $e.Region -DisplayName $e.DisplayName)
    if ($abbreviations.Count -gt 0 -and $e.Slug -notin $abbreviations.Code) {
        $slugDiffers.Add([pscustomobject]@{ Region = $e.Region; Current = $e.Slug; Upstream = ($abbreviations | ForEach-Object { "'$($_.Code)' ($($_.Source))" }) -join ', ' })
    }
}

# Sovereign cloud regions aren't on the Microsoft Learn regions list, so jlaundry.nz is the source for
# finding new ones; the abbreviation offered is still Microsoft's where it has one.
$newSovereign = foreach ($region in $abbreviationByRegion.Keys | Sort-Object) {
    $row = $abbreviationByRegion[$region]
    if ($row['Cloud'] -and $row['Cloud'] -ne 'Global' -and -not $existingByRegion[$region] -and $region -notin $ExcludedRegions) {
        $preferred = @(Get-RegionAbbreviation -Region $region -DisplayName $row['Azure Region (displayName)'])[0]
        [pscustomobject]@{ Region = $region; DisplayName = $row['Azure Region (displayName)']; Cloud = $row['Cloud']; Slug = $preferred.Code; Source = $preferred.Source }
    }
}

$removed = foreach ($e in $existing) {
    $known = $learnByRegion.Contains($e.Region) -or
    $abbreviationByRegion.ContainsKey($e.Region) -or
    $avmCodeByRegion.ContainsKey($e.Region) -or
    $learnCodesByKey.ContainsKey((ConvertTo-RegionKey $e.Region)) -or
    $learnCodesByKey.ContainsKey((ConvertTo-RegionKey $e.DisplayName))
    if (-not $known) {
        $e
    }
}

# --- Report ---

$reportLines = [System.Collections.Generic.List[string]]::new()
$reviewLines = [System.Collections.Generic.List[string]]::new()
$reportLines.Add("AzureCAF regionDefinition.json drift report - $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
$reportLines.Add("Compared $($existing.Count) existing entries against $($learnByRegion.Count) regions from Microsoft Learn, $($avmCodeByRegion.Count) + $($learnCodesByKey.Count) Microsoft geo-codes (AVM + Azure Backup docs) and $($abbreviationByRegion.Count) abbreviations from jlaundry.nz.")
$reportLines.Add('')

$reportLines.Add("== New: an abbreviation is available ($($newWithSlug.Count)) ==")
foreach ($n in $newWithSlug) {
    $reportLines.Add("  $($n.Region) [$($n.DisplayName)] -> slug '$($n.Slug)' from $($n.Source), paired region '$($n.PairedRegion)'")
}
$reportLines.Add('')

Add-DriftSection -Report $reportLines -Review $reviewLines -Title "New: the available abbreviation is already used by another entry - coin one by hand" -Item @(
    foreach ($n in $newSlugCollision) {
        "$($n.Region) [$($n.DisplayName)] -> slug '$($n.Slug)' from $($n.Source) is already taken"
    }
)

Add-DriftSection -Report $reportLines -Review $reviewLines -Title "New: no abbreviation available - coin one by hand" -Item @(
    foreach ($n in $newNoSlug) {
        "$($n.Region) [$($n.DisplayName)], paired region '$($n.PairedRegion)'"
    }
)

Add-DriftSection -Report $reportLines -Review $reviewLines -Title "New sovereign cloud regions on jlaundry.nz" -Item @(
    foreach ($n in $newSovereign) {
        "$($n.Region) [$($n.DisplayName)] ($($n.Cloud)) -> slug '$($n.Slug)' from $($n.Source)"
    }
)

$reportLines.Add("== Display name changed on Microsoft Learn ($($displayNameChanged.Count)) ==")
foreach ($c in $displayNameChanged) {
    $reportLines.Add("  $($c.Region): '$($c.Old)' -> '$($c.New)'")
}
$reportLines.Add('')

$reportLines.Add("== Paired region changed on Microsoft Learn ($($pairedRegionChanged.Count)) ==")
foreach ($c in $pairedRegionChanged) {
    $reportLines.Add("  $($c.Region): '$($c.Old)' -> '$($c.New)'")
}
$reportLines.Add('')

Add-DriftSection -Report $reportLines -Review $reviewLines -Title "Paired region couldn't be matched to a region on Microsoft Learn - check by hand" -Item @(
    foreach ($u in $unmappedPairedRegion) {
        "$($u.Region): paired with '$($u.PairedDisplayName)', currently stored as '$($u.Current)'"
    }
)

Add-DriftSection -Report $reportLines -Review $reviewLines -Title "Slug differs from the upstream abbreviation - breaking change, review only, never auto-applied" -Item @(
    foreach ($s in $slugDiffers) {
        "$($s.Region): '$($s.Current)', upstream $($s.Upstream) (if applied, add '$($s.Current)' to the entry's PreviousSlugs so -Region '$($s.Current)' keeps working)"
    }
)

Add-DriftSection -Report $reportLines -Review $reviewLines -Title "In regionDefinition.json but in none of the sources - review for rename/removal" -Item @(
    foreach ($r in $removed) {
        "$($r.Region) [$($r.DisplayName)] (slug '$($r.Slug)')"
    }
)

if ($AutoApply) {
    $updatedEntries = [System.Collections.Generic.List[object]]::new($existing)

    foreach ($n in $newWithSlug) {
        $updatedEntries.Add([pscustomobject][ordered]@{
                Region       = $n.Region
                DisplayName  = $n.DisplayName
                Slug         = $n.Slug
                PairedRegion = $n.PairedRegion
            })
    }

    foreach ($c in $displayNameChanged) {
        $existingByRegion[$c.Region].DisplayName = $c.New
    }

    foreach ($c in $pairedRegionChanged) {
        $existingByRegion[$c.Region].PairedRegion = $c.New
    }

    $changeCount = $newWithSlug.Count + $displayNameChanged.Count + $pairedRegionChanged.Count
    $reportLines.Add("== Auto-applied ($($newWithSlug.Count) new, $($displayNameChanged.Count) display name update(s), $($pairedRegionChanged.Count) paired region update(s)) ==")

    if ($changeCount -gt 0) {
        $sorted = $updatedEntries | Sort-Object Region
        Set-Content -Path $Path -Value ($sorted | ConvertTo-Json -Depth 5)
        $reportLines.Add("$Path was updated with the changes above. Any other entries above still need manual review.")
    }
    else {
        $reportLines.Add("$Path was NOT modified - no mechanical changes were found. Entries above, if any, need manual review.")
    }
}
else {
    $reportLines.Add('regionDefinition.json was NOT modified. Update it by hand using the entries above (or rerun with -AutoApply), then commit the change.')
}

$report = $reportLines -join "`n"
Write-Output $report

if ($ReportPath) {
    Set-Content -Path $ReportPath -Value $report
    Write-Output "`nReport also written to $ReportPath"
}

if ($ReviewPath) {
    Set-DriftReviewFile -Path $ReviewPath -Review $reviewLines
    Write-Output "Items that need a decision written to $ReviewPath"
}
