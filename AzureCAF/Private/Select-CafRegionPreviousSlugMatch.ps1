function Select-CafRegionPreviousSlugMatch {
    <#
    .SYNOPSIS
        Filters region definitions to those that used -Value as their abbreviation in an earlier release.
    .DESCRIPTION
        Matches -Value exactly (case-insensitive, never as a substring) against each entry's optional
        PreviousSlugs, so a region abbreviation that's been changed keeps resolving instead of breaking
        scripts that still pass it to -Region. Callers only use this once no entry matches -Value as a
        current ARM name, display name or slug, so a current value always wins over a previous one.

        Writes a warning naming the current slug for each match; names are still always generated with
        the current slug.
    .PARAMETER InputObject
        The region definitions to filter.
    .PARAMETER Value
        The abbreviation to match, e.g. 'esc'.
    .EXAMPLE
        Select-CafRegionPreviousSlugMatch -InputObject (Get-CafRegionDefinition) -Value 'esc'

        Returns the Spain Central entry (now 'spc'), with a warning.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]
        $InputObject,

        [Parameter(Mandatory)]
        [string]
        $Value
    )

    $previous = @($InputObject | Where-Object { $_.PreviousSlugs -contains $Value })
    foreach ($definition in $previous) {
        Write-Warning "'$Value' is a previous abbreviation for $($definition.Region) [$($definition.DisplayName)], which now uses '$($definition.Slug)'. Names are generated with '$($definition.Slug)'; use -Region '$($definition.Region)' or '$($definition.Slug)' instead."
    }
    $previous
}
