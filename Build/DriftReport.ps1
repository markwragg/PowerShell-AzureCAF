<#
.SYNOPSIS
    Helper functions shared by the scripts that report drift in the module's bundled data. Dot-source
    this file; it does nothing when run on its own.
#>

function Add-DriftSection {
    <#
    .SYNOPSIS
        Adds a titled section to a drift report and, if it lists anything, to the list of items that
        need a person to decide on them.
    #>
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [System.Collections.Generic.List[string]]
        $Report,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [System.Collections.Generic.List[string]]
        $Review,

        [Parameter(Mandatory)]
        [string]
        $Title,

        [AllowNull()]
        [string[]]
        $Item
    )

    $Items = @($Item | Where-Object { $_ })

    $Report.Add("== $Title ($($Items.Count)) ==")
    foreach ($Line in $Items) {
        $Report.Add("  $Line")
    }
    $Report.Add('')

    if ($Items.Count -gt 0) {
        $Review.Add("### $Title")
        $Review.Add('')
        foreach ($Line in $Items) {
            # As code, so Markdown doesn't treat a value such as '<DNS domain name>' as HTML.
            $Review.Add("- ``$Line``")
        }
        $Review.Add('')
    }
}

function Set-DriftReviewFile {
    <#
    .SYNOPSIS
        Writes the items that need a decision to a Markdown file. The file is written even when there
        are none, so that a missing file always means the script didn't finish.
    #>
    param(
        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [System.Collections.Generic.List[string]]
        $Review
    )

    Set-Content -Path $Path -Value ($Review -join "`n").Trim()
}
