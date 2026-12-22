# Tests for the scripts behind the Refresh definitions workflow. Everything they fetch is mocked.
BeforeAll {
    $BuildPath = (Resolve-Path "$PSScriptRoot/../../Build").ProviderPath

    function New-TestEntry {
        param($ResourceType, $Resource, $Slug, $Terraform)
        [pscustomobject]@{ ResourceType = $ResourceType; Resource = $Resource; Slug = $Slug; TerraformResourceType = $Terraform }
    }
}

Describe 'Add-TerraformResourceType.ps1' {

    BeforeAll {
        Mock Invoke-RestMethod { @([pscustomobject]@{ name = 'r'; sha = 'abc' }) } -ParameterFilter { $Uri -like '*/contents/website/docs' }
        Mock Invoke-RestMethod {
            [pscustomobject]@{ truncated = $false; tree = @(
                    [pscustomobject]@{ path = 'linux_virtual_machine.html.markdown' }
                    [pscustomobject]@{ path = 'key_vault.html.markdown' }
                )
            }
        } -ParameterFilter { $Uri -like '*/git/trees/*' }
        Mock Invoke-RestMethod { @() } -ParameterFilter { $Uri -like '*aztfmod*' }

        $DataPath = Join-Path $TestDrive 'tf.json'
        $ReviewPath = Join-Path $TestDrive 'tf-review.md'
        ConvertTo-Json -InputObject @(
            New-TestEntry 'Microsoft.Compute/virtualMachines' 'Virtual machine' 'vm' @('azurerm_linux_virtual_machine', 'azurerm_gone_virtual_machine')
            New-TestEntry 'Microsoft.KeyVault/vaults' 'Key vault' 'kv' 'azurerm_key_vault'
            New-TestEntry 'Microsoft.Test/unmapped' 'Unmapped' 'um' $null
        ) | Set-Content -Path $DataPath

        $null = & "$BuildPath/Add-TerraformResourceType.ps1" -Path $DataPath -ReviewPath $ReviewPath
        $Review = Get-Content -Path $ReviewPath -Raw
    }

    It 'Reports only the missing name of a resource type with several' {
        $Review | Should -Match "'azurerm_gone_virtual_machine' no longer found"
        $Review | Should -Not -Match 'azurerm_linux_virtual_machine'
    }

    It 'Leaves out names that exist and entries that were never mapped' {
        $Review | Should -Not -Match 'key_vault|unmapped'
    }
}

Describe 'Update-ResourceDefinition.ps1' {

    BeforeAll {
        $DataPath = Join-Path $TestDrive 'resource.json'
        $ReviewedPath = Join-Path $TestDrive 'reviewed.json'
        $ReviewPath = Join-Path $TestDrive 'resource-review.md'
        $ReportPath = Join-Path $TestDrive 'resource-report.txt'

        ConvertTo-Json -InputObject @(
            New-TestEntry 'Microsoft.Test/changed' 'Changed' 'old'
            New-TestEntry 'Microsoft.Test/kept' 'Kept' 'kept'
            New-TestEntry 'Microsoft.Test/gone' 'Gone' 'gone'
        ) | Set-Content -Path $DataPath
        @{
            NotAdded   = @(
                @{ Entry = "Microsoft.Test/declined [Declined] -> slug 'dec'"; Reason = 'Test' }
                @{ Entry = "Microsoft.Test/reslugged [Reslugged] -> slug 'before'"; Reason = 'Test' }
            )
            NotOnGuide = @("Microsoft.Test/kept [Kept] (slug 'kept')")
        } | ConvertTo-Json -Depth 3 | Set-Content -Path $ReviewedPath
    }

    Context 'When the guide can be read' {

        BeforeAll {
            Mock Invoke-WebRequest {
                $Rows = @(
                    '<tr><td>Changed</td><td>Microsoft.Test/changed</td><td>new</td></tr>'
                    '<tr><td>Declined</td><td>Microsoft.Test/declined</td><td>dec</td></tr>'
                    '<tr><td>Reslugged</td><td>Microsoft.Test/reslugged</td><td>after</td></tr>'
                )
                [pscustomobject]@{ Content = "<table>$($Rows -join '')</table>" }
            }

            $null = & "$BuildPath/Update-ResourceDefinition.ps1" -Path $DataPath -ReviewedPath $ReviewedPath -ReviewPath $ReviewPath -ReportPath $ReportPath
            $Review = Get-Content -Path $ReviewPath -Raw
        }

        It 'Lists a changed abbreviation and an entry that has left the guide' {
            $Review | Should -Match "Microsoft.Test/changed \[Changed\]: 'old' -> 'new'"
            $Review | Should -Match 'Microsoft.Test/gone'
        }

        It 'Leaves out reviewed differences but counts them in the report' {
            $Review | Should -Not -Match 'Microsoft.Test/(declined|kept)'
            Get-Content -Path $ReportPath -Raw | Should -Match 'Not listed: 2 difference'
        }

        It 'Lists a reviewed difference again when its abbreviation changes' {
            $Review | Should -Match "Microsoft.Test/reslugged \[Reslugged\] -> slug 'after'"
        }
    }

    It 'Fails, without writing a list, when nothing can be parsed from the guide' {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = '<p>New layout</p>' } }
        $NoReview = Join-Path $TestDrive 'none.md'

        { & "$BuildPath/Update-ResourceDefinition.ps1" -Path $DataPath -ReviewedPath $ReviewedPath -ReviewPath $NoReview } |
            Should -Throw '*page layout may have changed*'
        Test-Path -Path $NoReview | Should -BeFalse
    }
}

Describe 'reviewedDrift.json' {

    BeforeAll {
        $Reviewed = Get-Content -Path "$BuildPath/reviewedDrift.json" -Raw | ConvertFrom-Json
        $Data = Get-Content -Path "$BuildPath/../AzureCAF/Private/resourceDefinition.json" -Raw | ConvertFrom-Json
    }

    It 'Only lists entries that resourceDefinition.json has' {
        $Known = $Data | ForEach-Object { "$($_.ResourceType) [$($_.Resource)] (slug '$($_.Slug)')" }
        $Reviewed.NotOnGuide | Where-Object { $_ -notin $Known } | Should -BeNullOrEmpty
    }

    It 'Gives a reason for every type that was left out' {
        $Reviewed.NotAdded | Where-Object { -not $_.Reason } | Should -BeNullOrEmpty
    }
}

Describe 'Update-ReviewIssue.ps1' {

    BeforeAll {
        function gh { }
        # A hashtable, because $script: in a mock means the script that called it.
        $State = @{}
        $ListPath = Join-Path $TestDrive 'list.md'
        $EmptyPath = Join-Path $TestDrive 'empty.md'
        $MissingPath = Join-Path $TestDrive 'missing.md'
        Set-Content -Path $ListPath -Value "### Changed`n`n- ``Item one``"
        Set-Content -Path $EmptyPath -Value ''
    }

    BeforeEach {
        $State.Calls = [System.Collections.Generic.List[string]]::new()
        $State.OpenIssues = '[]'
        $State.SentBody = $null
        Mock gh {
            $global:LASTEXITCODE = 0
            $State.Calls.Add("$($args[0]) $($args[1])")
            $FileIndex = [array]::IndexOf($args, '--body-file')
            if ($FileIndex -ge 0) { $State.SentBody = [System.IO.File]::ReadAllText($args[$FileIndex + 1]) }
            if ($args[1] -eq 'list') { $State.OpenIssues }
        }
    }

    It 'Opens an issue when there is something to decide' {
        & "$BuildPath/Update-ReviewIssue.ps1" -Path $ListPath, $EmptyPath
        $State.Calls | Should -Be 'issue list', 'label create', 'issue create'
        $State.SentBody | Should -Match 'Item one'
        $State.SentBody | Should -Not -Match 'may be incomplete'
    }

    It 'Does nothing when the open issue already has the same list' {
        & "$BuildPath/Update-ReviewIssue.ps1" -Path $ListPath, $EmptyPath
        $State.OpenIssues = ConvertTo-Json -InputObject @(@{ number = 7; body = $State.SentBody -replace "`n", "`r`n" })
        $State.Calls.Clear()

        $null = & "$BuildPath/Update-ReviewIssue.ps1" -Path $ListPath, $EmptyPath
        $State.Calls | Should -Be 'issue list'
    }

    It 'Updates the open issue and comments when the list has changed' {
        $State.OpenIssues = '[{"number":7,"body":"Old list"}]'
        & "$BuildPath/Update-ReviewIssue.ps1" -Path $ListPath, $EmptyPath
        $State.Calls | Should -Be 'issue list', 'issue edit', 'issue comment'
    }

    It 'Closes the open issue when nothing is left' {
        $State.OpenIssues = '[{"number":7,"body":"Old list"}]'
        & "$BuildPath/Update-ReviewIssue.ps1" -Path $EmptyPath
        $State.Calls | Should -Be 'issue list', 'issue close'
    }

    It 'Does nothing when there is nothing to decide and no open issue' {
        $null = & "$BuildPath/Update-ReviewIssue.ps1" -Path $EmptyPath
        $State.Calls | Should -Be 'issue list'
    }

    It 'Leaves the open issue alone when nothing is listed but a check did not finish' {
        $State.OpenIssues = '[{"number":7,"body":"Old list"}]'
        & "$BuildPath/Update-ReviewIssue.ps1" -Path $EmptyPath, $MissingPath -WarningAction SilentlyContinue
        $State.Calls | Should -Be 'issue list'
    }

    It 'Says the list may be incomplete when a check did not finish' {
        & "$BuildPath/Update-ReviewIssue.ps1" -Path $ListPath, $MissingPath
        $State.SentBody | Should -Match 'may be incomplete.*missing\.md'
    }

    It 'Fails when gh fails' {
        Mock gh { $global:LASTEXITCODE = 1 }
        { & "$BuildPath/Update-ReviewIssue.ps1" -Path $ListPath } | Should -Throw '*failed with exit code 1*'
        $global:LASTEXITCODE = 0
    }
}
