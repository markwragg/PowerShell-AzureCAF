BeforeAll {
    if (-not $env:BHProjectName) {
        $env:BHProjectName = (Get-ChildItem "$PSScriptRoot\..\..\*.psm1" -Recurse).BaseName
    }

    Get-Module $env:BHProjectName | Remove-Module -Force -ErrorAction Ignore
    Import-Module (Join-Path "$PSScriptRoot\..\.." $env:BHProjectName) -Force
}

Describe 'Export-CafResourceType' {

    Context 'CSV export' {

        It 'Exports every resource type when nothing is piped in' {
            $Path = Join-Path $TestDrive 'all.csv'
            Export-CafResourceType -Path $Path

            (Import-Csv -Path $Path).Count | Should -Be (Get-CafResourceType).Count
        }

        It 'Exports only the piped-in subset' {
            $Path = Join-Path $TestDrive 'kv.csv'
            Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path $Path

            $Rows = @(Import-Csv -Path $Path)
            $Rows | Should -HaveCount 1
            $Rows[0].ResourceType | Should -Be 'Microsoft.KeyVault/vaults'
            $Rows[0].Slug | Should -Be 'kv'
            $Rows[0].TerraformResourceType | Should -Be 'azurerm_key_vault'
        }

        It 'Joins an array-valued TerraformResourceType with a semicolon rather than exporting the raw type name' {
            $Path = Join-Path $TestDrive 'vm.csv'
            Get-CafResourceType -ResourceType 'Microsoft.Compute/virtualMachines' | Export-CafResourceType -Path $Path

            (Import-Csv -Path $Path)[0].TerraformResourceType |
                Should -Be 'azurerm_linux_virtual_machine; azurerm_windows_virtual_machine'
        }
    }

    Context 'Markdown export' {

        It 'Writes a Markdown table with a header, separator and one row per item' {
            $Path = Join-Path $TestDrive 'kv.md'
            Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path $Path

            $Lines = Get-Content -Path $Path
            $Lines[0] | Should -Match '^\| ResourceType \| Resource \|'
            $Lines[1] | Should -Match '^\| --- \| --- \|'
            $Lines[2] | Should -Match 'Microsoft\.KeyVault/vaults'
            $Lines.Count | Should -Be 3
        }

        It 'Joins an array-valued TerraformResourceType with a semicolon in the Markdown cell' {
            $Path = Join-Path $TestDrive 'vm.md'
            Get-CafResourceType -ResourceType 'Microsoft.Compute/virtualMachines' | Export-CafResourceType -Path $Path

            (Get-Content -Path $Path)[2] | Should -Match 'azurerm_linux_virtual_machine; azurerm_windows_virtual_machine'
        }

        It 'Accepts a .markdown extension too' {
            $Path = Join-Path $TestDrive 'kv.markdown'
            Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path $Path

            Test-Path -Path $Path | Should -BeTrue
        }

        It 'Escapes a pipe character in a cell value so the table stays well-formed' {
            $Path = Join-Path $TestDrive 'escaped.md'
            [pscustomobject]@{
                ResourceType = 'Microsoft.Test/thing'
                Resource     = 'Has | a pipe'
                Slug         = 'tp'
                Scope        = 'global'
                MinLength    = 1
                MaxLength    = 10
                Lowercase    = $false
                Dashes       = $true
            } | Export-CafResourceType -Path $Path

            (Get-Content -Path $Path)[2] | Should -Match 'Has \\\| a pipe'
        }
    }

    Context 'JSON export' {

        It 'Exports every resource type as a JSON array when nothing is piped in' {
            $Path = Join-Path $TestDrive 'all.json'
            Export-CafResourceType -Path $Path

            $Json = Get-Content -Path $Path -Raw
            $Json.TrimStart() | Should -Match '^\['
            # ForEach-Object unrolls the array, which Windows PowerShell's ConvertFrom-Json emits as one object.
            @($Json | ConvertFrom-Json | ForEach-Object { $_ }).Count | Should -Be (Get-CafResourceType).Count
        }

        It 'Writes a single resource type as a one-item array' {
            $Path = Join-Path $TestDrive 'kv.json'
            Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path $Path

            (Get-Content -Path $Path -Raw).TrimStart() | Should -Match '^\['
            $Items = @(Get-Content -Path $Path -Raw | ConvertFrom-Json | ForEach-Object { $_ })
            $Items | Should -HaveCount 1
            $Items[0].ResourceType | Should -Be 'Microsoft.KeyVault/vaults'
            $Items[0].Slug | Should -Be 'kv'
            $Items[0].MaxLength | Should -Be 24
            $Items[0].Lowercase | Should -BeOfType [bool]
        }

        It 'Writes TerraformResourceType as an array, whether it has one value, several or none' {
            $Path = Join-Path $TestDrive 'tf.json'
            Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path $Path
            (Get-Content -Path $Path -Raw) | Should -Match '"TerraformResourceType":\s*\[\s*"azurerm_key_vault"\s*\]'

            Get-CafResourceType -ResourceType 'Microsoft.Compute/virtualMachines' | Export-CafResourceType -Path $Path -Force
            (Get-Content -Path $Path -Raw | ConvertFrom-Json)[0].TerraformResourceType |
                Should -Be @('azurerm_linux_virtual_machine', 'azurerm_windows_virtual_machine')

            Get-CafResourceType | Where-Object { -not $_.TerraformResourceType } | Select-Object -First 1 |
                Export-CafResourceType -Path $Path -Force
            (Get-Content -Path $Path -Raw) | Should -Match '"TerraformResourceType":\s*\[\s*\]'
        }

        It 'Includes NoConventionReason, null for resource types whose names can be generated' {
            $Path = Join-Path $TestDrive 'reason.json'
            @(Get-CafResourceType -ResourceType 'Microsoft.Network/dnsZones') + @(Get-CafResourceType -Alias 'kv') |
                Export-CafResourceType -Path $Path

            $Items = Get-Content -Path $Path -Raw | ConvertFrom-Json
            ($Items | Where-Object Slug -EQ 'dnsz').NoConventionReason | Should -Match 'domain name'
            (Get-Content -Path $Path -Raw) | Should -Match '"NoConventionReason":\s*null'
        }

        It 'Writes UTF-8 without a byte order mark' {
            $Path = Join-Path $TestDrive 'nobom.json'
            Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path $Path

            $Bytes = [System.IO.File]::ReadAllBytes($Path)
            $Bytes[0] | Should -Be ([byte][char]'[')
        }

        It 'Writes the same plain JSON for a .jsonc extension' {
            $JsonPath = Join-Path $TestDrive 'same.json'
            $JsoncPath = Join-Path $TestDrive 'same.jsonc'
            Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path $JsonPath
            Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path $JsoncPath

            Get-Content -Path $JsoncPath -Raw | Should -BeExactly (Get-Content -Path $JsonPath -Raw)
        }

        It 'Resolves a relative -Path against the current location' {
            Push-Location -Path $TestDrive
            try {
                Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path 'relative.json'
            }
            finally {
                Pop-Location
            }

            Test-Path -Path (Join-Path $TestDrive 'relative.json') | Should -BeTrue
        }
    }

    Context 'Validation' {

        It 'Errors for an unsupported file extension' {
            $Path = Join-Path $TestDrive 'all.txt'
            { Export-CafResourceType -Path $Path -ErrorAction Stop } | Should -Throw
        }

        It 'Refuses to overwrite an existing file without -Force' {
            $Path = Join-Path $TestDrive 'existing.csv'
            Export-CafResourceType -Path $Path
            { Export-CafResourceType -Path $Path -ErrorAction Stop } | Should -Throw
        }

        It 'Overwrites an existing file with -Force' {
            $Path = Join-Path $TestDrive 'overwrite.csv'
            Export-CafResourceType -Path $Path
            { Get-CafResourceType -Alias 'kv' | Export-CafResourceType -Path $Path -Force -ErrorAction Stop } | Should -Not -Throw
            @(Import-Csv -Path $Path).Count | Should -Be 1
        }

        It 'Does not write the file when -WhatIf is specified' {
            $Path = Join-Path $TestDrive 'whatif.csv'
            Export-CafResourceType -Path $Path -WhatIf

            Test-Path -Path $Path | Should -BeFalse
        }
    }
}
