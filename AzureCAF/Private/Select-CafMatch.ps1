function Select-CafMatch {
    <#
    .SYNOPSIS
        Filters a collection to the items whose property exactly matches a value, falling back to a
        partial ('contains') match only when nothing matches exactly.
    .DESCRIPTION
        Used by Get-CafResourceName/Get-CafResourceType to make -ResourceType/-Resource match as a substring
        for convenience, without that breaking exact lookups: partial matching alone is ambiguous for
        values like 'Microsoft.Compute/virtualMachines', since (case-insensitively) it's also a
        substring of 'Microsoft.Compute/virtualMachineScaleSets'. Checking for an exact match first means
        a fully-qualified value always resolves to itself, and the substring fallback only kicks in when
        there was no exact match to begin with.
    .EXAMPLE
        Select-CafMatch -InputObject $definitions -Property ResourceType -Value 'Microsoft.Compute/virtualMachines'
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Property', Justification = 'False positive: -Property is used inside the .Where() method scriptblocks, which PSScriptAnalyzer does not trace into.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object[]]
        $InputObject,

        [Parameter(Mandatory)]
        [string]
        $Property,

        [Parameter(Mandatory)]
        [string]
        $Value
    )

    # The .Where() method rather than the Where-Object cmdlet: this runs on every name generated or
    # tested (often several times per call), and avoiding the pipeline makes it many times faster.
    $exact = @($InputObject.Where({ $_.$Property -eq $Value }))
    if ($exact.Count -gt 0) {
        return $exact
    }

    $pattern = Get-CafWildcardPattern -Value $Value
    @($InputObject.Where({ $_.$Property -like $pattern }))
}
