<#
.SYNOPSIS
    Keeps one GitHub issue listing the upstream data changes that need a person to decide on them.
.DESCRIPTION
    The Refresh definitions workflow only opens a pull request when there's a mechanical change to
    commit, so a change that's only ever reported, such as a changed abbreviation, needs somewhere else
    to be seen. This script takes the lists written by the refresh scripts' -ReviewPath and:

    - opens an issue, labelled data-review, if there's something to decide and no open issue yet.
    - updates the open issue and comments on it if the list has changed. The comment is there because
      GitHub doesn't notify anyone when an issue's description is edited.
    - does nothing if the list is the same as last time.
    - closes the issue once there's nothing left to decide, but only if every list was written.

    Needs the GitHub CLI (gh), signed in or with GH_TOKEN set, with permission to write issues.
.PARAMETER Path
    The lists to read. One that doesn't exist is treated as a check that didn't finish.
.EXAMPLE
    ./Build/Update-ReviewIssue.ps1 -Path ./resource-review.md, ./region-review.md

    Opens, updates or closes the issue to match the two lists.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string[]]
    $Path
)

$Label = 'data-review'
$Title = 'Upstream data changes need a decision'

function Invoke-Gh {
    $Output = gh @args
    if ($LASTEXITCODE -ne 0) {
        throw "gh $($args[0]) $($args[1]) failed with exit code $LASTEXITCODE."
    }
    $Output
}

$Missing = @($Path | Where-Object { -not (Test-Path -Path $_) })
$Lists = @(foreach ($File in $Path | Where-Object { $_ -notin $Missing }) {
        # Cast because -Raw returns nothing for an empty file.
        $Content = ([string](Get-Content -Path $File -Raw)).Trim()
        if ($Content) { $Content }
    })

$Issue = Invoke-Gh issue list --label $Label --state open --limit 1 --json 'number,body' |
    Out-String | ConvertFrom-Json | Select-Object -First 1

if ($Lists.Count -eq 0) {
    if ($Missing.Count -gt 0) {
        Write-Warning "Nothing to decide in the lists that were written, but these are missing, so any open issue is left as it is: $($Missing -join ', ')"
    }
    elseif ($Issue) {
        Invoke-Gh issue close $Issue.number --comment 'The latest refresh found nothing left to decide.'
    }
    else {
        Write-Output 'Nothing to decide.'
    }
    return
}

$Body = @(
    'The weekly refresh found these differences between the module''s data and its upstream sources. None of them are applied automatically.'
    ''
    $Lists -join "`n`n"
    ''
    '### What to do'
    ''
    'For each one, either change `resourceDefinition.json` or `regionDefinition.json`, or, for a difference in resource types that should stay, record it in `Build/reviewedDrift.json`. This issue is updated by the next refresh and closes itself when nothing is left.'
    if ($Missing.Count -gt 0) {
        ''
        "**This list may be incomplete.** These checks didn't finish: $(($Missing | Split-Path -Leaf) -join ', ')"
    }
) -join "`n"

# GitHub can return the body with CRLF line endings.
if ($Issue -and ($Issue.body -replace "`r`n", "`n").Trim() -eq $Body.Trim()) {
    Write-Output "Issue #$($Issue.number) is already up to date."
    return
}

# A file rather than --body, because Windows PowerShell mangles quotes in native arguments.
$BodyFile = [System.IO.Path]::GetTempFileName()
try {
    [System.IO.File]::WriteAllText($BodyFile, $Body)

    if ($Issue) {
        Invoke-Gh issue edit $Issue.number --body-file $BodyFile
        Invoke-Gh issue comment $Issue.number --body 'The latest refresh changed this list. See the updated description.'
    }
    else {
        Invoke-Gh label create $Label --force --color fbca04 --description 'Upstream data change that needs a decision'
        Invoke-Gh issue create --title $Title --label $Label --body-file $BodyFile
    }
}
finally {
    Remove-Item -Path $BodyFile
}
