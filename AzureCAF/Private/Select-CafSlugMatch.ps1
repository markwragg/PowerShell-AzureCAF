function Select-CafSlugMatch {
    <#
    .SYNOPSIS
        Filters resource definitions by CAF abbreviation, falling back to an entry's previous
        abbreviations if no current one matches.
    .DESCRIPTION
        Matches -Value against each entry's current Slug the same way Select-CafMatch does (exact
        match first, then wildcard/substring). Only if that finds nothing does it look at each entry's
        optional PreviousSlugs - an array of abbreviations the entry used in an earlier release of
        the module - so a slug that's been changed keeps resolving instead of breaking scripts that
        still pass it to -Alias.

        Previous slugs only ever match exactly (never as a substring, so a retired abbreviation can't
        produce surprise matches) and a current slug always wins over a previous one, so an
        abbreviation that's been reassigned to a different resource type resolves to its new owner.
        A match on a previous slug writes a warning naming the current slug to switch to; names are
        still always generated with the current slug.
    .PARAMETER InputObject
        The resource definitions to filter.
    .PARAMETER Value
        The abbreviation to match, e.g. 'vm'.
    .EXAMPLE
        Select-CafSlugMatch -InputObject (Get-CafResourceDefinition) -Value 'opic'

        Returns the Log Analytics dedicated cluster entry (now 'lac'), with a warning.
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

    $current = @(Select-CafMatch -InputObject $InputObject -Property Slug -Value $Value)
    if ($current.Count -gt 0) {
        return $current
    }

    $previous = @($InputObject | Where-Object { $_.PreviousSlugs -contains $Value })
    foreach ($definition in $previous) {
        Write-Warning "'$Value' is a previous abbreviation for $($definition.ResourceType) [$($definition.Resource)], which now uses '$($definition.Slug)'. Names are generated with '$($definition.Slug)'; use -Alias '$($definition.Slug)' instead."
    }
    $previous
}
