<#
.SYNOPSIS
    Reports on how regionDefinition.json has drifted from Microsoft's published list of Azure regions
    and jlaundry.nz's region abbreviations, so a maintainer can keep the module's region coverage
    current.
.DESCRIPTION
    regionDefinition.json is a curated, static data file. Region names, existence and pairings come
    from Microsoft's official "Azure regions list" page, but Microsoft doesn't publish an abbreviation
    for every region, so slugs come from jlaundry.nz's Azure region abbreviations table (its "Short
    Name (CAF)" column) - with a few coined by hand where neither source has one. This script finds
    out *what's changed* since the file was last curated:

    - Re-fetches and re-parses the Microsoft Learn regions list (public cloud regions only - the page
      doesn't list sovereign cloud regions).
    - Re-fetches and re-parses the jlaundry.nz abbreviations table (public and sovereign clouds).
    - Flags public regions on the Microsoft Learn page that aren't in regionDefinition.json yet
      ("new"), separating ones jlaundry.nz already has a CAF abbreviation for, versus ones that need
      an abbreviation coined by hand.
    - Flags display name and paired region changes for existing entries, taken from Microsoft Learn.
    - Flags existing entries whose slug differs from jlaundry.nz's current CAF abbreviation. These are
      only ever reported: changing a region's slug changes every resource name generated with it.
    - Flags sovereign cloud regions on jlaundry.nz that aren't in regionDefinition.json yet.
    - Flags regionDefinition.json entries that appear in neither source ("removed/renamed" - needs
      human review). jlaundry.nz entries that aren't on the Microsoft Learn page are deliberately
      never treated as new public regions, since several of them are retired or not generally
      available (see the README).

    By default regionDefinition.json is never modified. Pass -AutoApply to have it apply the subset
    of changes that are mechanical and don't require human judgement: new public regions that
    jlaundry.nz has a CAF abbreviation for (as long as it doesn't collide with an existing slug), and
    display name / paired region changes for existing entries.
.PARAMETER Path
    Path to the regionDefinition.json file to report on (and, with -AutoApply, update). Defaults to
    the module's own copy at AzureCAF/Private/regionDefinition.json.
.PARAMETER AutoApply
    Apply new regions with a known, non-colliding abbreviation, and display name / paired region
    changes, directly to -Path. Everything else is still left for manual review.
.PARAMETER ReportPath
    Optional path to also write the report to as a text file, in addition to the console.
.EXAMPLE
    ./Build/Update-RegionDefinition.ps1

    Reports on new/changed/removed regions compared to Microsoft Learn and jlaundry.nz.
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
    $ReportPath
)

$RegionsListUrl = 'https://learn.microsoft.com/en-us/azure/reliability/regions-list'
$AbbreviationsUrl = 'https://www.jlaundry.nz/2022/azure_region_abbreviations/'

# Regions jlaundry.nz lists that were deliberately left out of regionDefinition.json because they're
# retired or not generally available (see the README) - excluded so they aren't re-reported every run.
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

$existing = @(Get-Content -Path $Path -Raw | ConvertFrom-Json)
$existingByRegion = @{}
$existingSlugs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($e in $existing) {
    $existingByRegion[$e.Region] = $e
    [void]$existingSlugs.Add($e.Slug)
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

    $abbreviation = $abbreviationByRegion[$region]
    $upstreamSlug = if ($abbreviation) { $abbreviation['Short Name (CAF)'] }

    $match = $existingByRegion[$region]
    if (-not $match) {
        $candidate = [pscustomobject]@{ Region = $region; DisplayName = $displayName; Slug = $upstreamSlug; PairedRegion = $pairedRegion }
        if (-not $upstreamSlug) {
            $newNoSlug.Add($candidate)
        }
        elseif ($existingSlugs.Contains($upstreamSlug)) {
            $newSlugCollision.Add($candidate)
        }
        else {
            $newWithSlug.Add($candidate)
            [void]$existingSlugs.Add($upstreamSlug)
        }
        continue
    }

    if ($match.DisplayName -cne $displayName) {
        $displayNameChanged.Add([pscustomobject]@{ Region = $region; Old = $match.DisplayName; New = $displayName })
    }

    if (-not $pairingUnresolved -and $match.PairedRegion -ne $pairedRegion) {
        $pairedRegionChanged.Add([pscustomobject]@{ Region = $region; Old = $match.PairedRegion; New = $pairedRegion })
    }

    if ($upstreamSlug -and $match.Slug -ne $upstreamSlug) {
        $slugDiffers.Add([pscustomobject]@{ Region = $region; Current = $match.Slug; Upstream = $upstreamSlug })
    }
}

# Sovereign cloud regions aren't on the Microsoft Learn page, so jlaundry.nz is the only source for them.
$newSovereign = foreach ($region in $abbreviationByRegion.Keys | Sort-Object) {
    $row = $abbreviationByRegion[$region]
    if ($row['Cloud'] -and $row['Cloud'] -ne 'Global' -and -not $existingByRegion[$region] -and $region -notin $ExcludedRegions) {
        [pscustomobject]@{ Region = $region; DisplayName = $row['Azure Region (displayName)']; Cloud = $row['Cloud']; Slug = $row['Short Name (CAF)'] }
    }
}

foreach ($e in $existing) {
    if (-not $learnByRegion.Contains($e.Region)) {
        $abbreviation = $abbreviationByRegion[$e.Region]
        if ($abbreviation -and $abbreviation['Short Name (CAF)'] -and $e.Slug -ne $abbreviation['Short Name (CAF)']) {
            $slugDiffers.Add([pscustomobject]@{ Region = $e.Region; Current = $e.Slug; Upstream = $abbreviation['Short Name (CAF)'] })
        }
    }
}

$removed = foreach ($e in $existing) {
    if (-not $learnByRegion.Contains($e.Region) -and -not $abbreviationByRegion.ContainsKey($e.Region)) {
        $e
    }
}

$reportLines = [System.Collections.Generic.List[string]]::new()
$reportLines.Add("AzureCAF regionDefinition.json drift report - $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
$reportLines.Add("Compared $($existing.Count) existing entries against $($learnByRegion.Count) regions from Microsoft Learn and $($abbreviationByRegion.Count) abbreviations from jlaundry.nz.")
$reportLines.Add('')

$reportLines.Add("== New: jlaundry.nz has a CAF abbreviation for it ($($newWithSlug.Count)) ==")
foreach ($n in $newWithSlug) {
    $reportLines.Add("  $($n.Region) [$($n.DisplayName)] -> slug '$($n.Slug)', paired region '$($n.PairedRegion)'")
}
$reportLines.Add('')

$reportLines.Add("== New: jlaundry.nz's abbreviation is already used by another entry - coin one by hand ($($newSlugCollision.Count)) ==")
foreach ($n in $newSlugCollision) {
    $reportLines.Add("  $($n.Region) [$($n.DisplayName)] -> slug '$($n.Slug)' is already taken")
}
$reportLines.Add('')

$reportLines.Add("== New: no abbreviation available - coin one by hand ($($newNoSlug.Count)) ==")
foreach ($n in $newNoSlug) {
    $reportLines.Add("  $($n.Region) [$($n.DisplayName)], paired region '$($n.PairedRegion)'")
}
$reportLines.Add('')

$reportLines.Add("== New sovereign cloud regions on jlaundry.nz ($(@($newSovereign).Count)) ==")
foreach ($n in $newSovereign) {
    $reportLines.Add("  $($n.Region) [$($n.DisplayName)] ($($n.Cloud)) -> slug '$($n.Slug)'")
}
$reportLines.Add('')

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

$reportLines.Add("== Paired region couldn't be matched to a region on Microsoft Learn - check by hand ($($unmappedPairedRegion.Count)) ==")
foreach ($u in $unmappedPairedRegion) {
    $reportLines.Add("  $($u.Region): paired with '$($u.PairedDisplayName)', currently stored as '$($u.Current)'")
}
$reportLines.Add('')

$reportLines.Add("== Slug differs from jlaundry.nz's CAF abbreviation - review only, never auto-applied ($($slugDiffers.Count)) ==")
foreach ($s in $slugDiffers) {
    $reportLines.Add("  $($s.Region): '$($s.Current)' (jlaundry.nz: '$($s.Upstream)')")
}
$reportLines.Add('')

$reportLines.Add("== In regionDefinition.json but in neither source - review for rename/removal ($(@($removed).Count)) ==")
foreach ($r in $removed) {
    $reportLines.Add("  $($r.Region) [$($r.DisplayName)] (slug '$($r.Slug)')")
}
$reportLines.Add('')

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
