BeforeAll {
    if (-not $env:BHProjectName) {
        $env:BHProjectName = (Get-ChildItem "$PSScriptRoot\..\..\*.psm1" -Recurse).BaseName
    }

    Get-Module $env:BHProjectName | Remove-Module -Force -ErrorAction Ignore
    Import-Module (Join-Path "$PSScriptRoot\..\.." $env:BHProjectName) -Force
}

Describe 'Resolve-CafRegion' {

    Context 'With controlled region definitions' {

        BeforeAll {
            Mock -ModuleName AzureCAF Get-CafRegionDefinition {
                @(
                    [pscustomobject]@{ Region = 'eastus'; DisplayName = 'East US'; Slug = 'eus' }
                    [pscustomobject]@{ Region = 'eastus2'; DisplayName = 'East US 2'; Slug = 'eus2' }
                    [pscustomobject]@{ Region = 'westeurope'; DisplayName = 'West Europe'; Slug = 'weu' }
                    [pscustomobject]@{ Region = 'canadaeast'; DisplayName = 'Canada East'; Slug = 'cne' }
                    [pscustomobject]@{ Region = 'australiaeast'; DisplayName = 'Australia East'; Slug = 'ae' }
                    [pscustomobject]@{ Region = 'contosoxyz'; DisplayName = 'Fabrikam Display Only'; Slug = 'fdo' }
                    [pscustomobject]@{ Region = 'spaincentral'; DisplayName = 'Spain Central'; Slug = 'spc'; PreviousSlugs = @('esc') }
                    [pscustomobject]@{ Region = 'reassigned'; DisplayName = 'Reassigned'; Slug = 'new'; PreviousSlugs = @('weu', 'westeu') }
                )
            }
        }

        It 'Resolves an exact match on the <Field>' -ForEach @(
            @{ Field = 'ARM region name'; Value = 'eastus' }
            @{ Field = 'display name'; Value = 'East US' }
            @{ Field = 'slug'; Value = 'eus' }
            @{ Field = 'ARM region name in a different case'; Value = 'EASTUS' }
        ) {
            InModuleScope AzureCAF -Parameters @{ Value = $Value } {
                (Resolve-CafRegion -Region $Value).Region | Should -Be 'eastus'
            }
        }

        It 'Prefers an exact slug match over a substring match in other ARM names' {
            # 'ae' is also a substring of 'canadaeast', but is Australia East's exact slug.
            InModuleScope AzureCAF {
                (Resolve-CafRegion -Region 'ae').Region | Should -Be 'australiaeast'
            }
        }

        It 'Resolves a previous slug (<Value>) exactly, with a warning naming the current slug' -ForEach @(
            @{ Value = 'esc' }
            @{ Value = 'ESC' }
        ) {
            InModuleScope AzureCAF -Parameters @{ Value = $Value } {
                $Result = Resolve-CafRegion -Region $Value -WarningVariable Warn -WarningAction SilentlyContinue
                $Result.Region | Should -Be 'spaincentral'
                $Result.Slug | Should -Be 'spc'
                $Warn[0] | Should -Match "is a previous abbreviation for spaincentral \[Spain Central\], which now uses 'spc'"
            }
        }

        It 'Prefers a current slug over the same value in another region''s PreviousSlugs' {
            InModuleScope AzureCAF {
                $Result = Resolve-CafRegion -Region 'weu' -WarningVariable Warn -WarningAction SilentlyContinue
                $Result.Region | Should -Be 'westeurope'
                $Warn | Should -BeNullOrEmpty
            }
        }

        It 'Prefers a previous slug over a substring match on an ARM region name' {
            # 'westeu' is a substring of 'westeurope', but an exact previous slug of 'reassigned'.
            InModuleScope AzureCAF {
                (Resolve-CafRegion -Region 'westeu' -WarningAction SilentlyContinue).Region | Should -Be 'reassigned'
            }
        }

        It 'Does not substring match on a previous slug' {
            InModuleScope AzureCAF {
                $Result = Resolve-CafRegion -Region 'es' -ErrorAction SilentlyContinue -WarningVariable Warn -WarningAction SilentlyContinue
                $Result.Region | Should -Not -Be 'spaincentral'
                $Warn | Should -Not -Match 'previous abbreviation'
            }
        }

        It 'Falls back to a substring match on the ARM region name' {
            InModuleScope AzureCAF {
                (Resolve-CafRegion -Region 'westeur' -WarningAction SilentlyContinue).Region | Should -Be 'westeurope'
            }
        }

        It 'Warns with the full ARM region name when <Value> only matches partially' -ForEach @(
            @{ Value = 'westeur' }
            @{ Value = 'Fabrikam' }
        ) {
            InModuleScope AzureCAF -Parameters @{ Value = $Value } {
                $null = Resolve-CafRegion -Region $Value -WarningVariable Warn -WarningAction SilentlyContinue
                $Warn | Should -HaveCount 1
                $Warn[0] | Should -Match "Partial match: -Region '$Value' resolved to"
            }
        }

        It 'Does not warn for an exact <Field> match' -ForEach @(
            @{ Field = 'ARM region name'; Value = 'EastUS' }
            @{ Field = 'display name'; Value = 'west europe' }
            @{ Field = 'slug'; Value = 'eus' }
        ) {
            InModuleScope AzureCAF -Parameters @{ Value = $Value } {
                $null = Resolve-CafRegion -Region $Value -WarningVariable Warn -WarningAction SilentlyContinue
                $Warn | Should -BeNullOrEmpty
            }
        }

        It 'Falls back to a substring match on the display name when no ARM name matches' {
            InModuleScope AzureCAF {
                (Resolve-CafRegion -Region 'Fabrikam').Region | Should -Be 'contosoxyz'
            }
        }

        It 'Does not substring match on the slug' {
            InModuleScope AzureCAF {
                Resolve-CafRegion -Region 'fd' -ErrorVariable Err -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
                $Err[0] | Should -Match "No Azure region matches 'fd'"
            }
        }

        It 'Writes an error and returns nothing for an unknown region' {
            InModuleScope AzureCAF {
                Resolve-CafRegion -Region 'nowhere' -ErrorVariable Err -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
                $Err[0] | Should -Match "No Azure region matches 'nowhere'"
            }
        }

        It 'Writes an error listing the candidates for an ambiguous region' {
            InModuleScope AzureCAF {
                Resolve-CafRegion -Region 'eastu' -ErrorVariable Err -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
                $Err[0] | Should -Match "'eastu' matches more than one Azure region"
                $Err[0] | Should -Match ([regex]::Escape('eastus [East US]'))
                $Err[0] | Should -Match ([regex]::Escape('eastus2 [East US 2]'))
            }
        }

        It 'Writes a non-terminating error' {
            InModuleScope AzureCAF {
                { Resolve-CafRegion -Region 'nowhere' -ErrorAction SilentlyContinue } | Should -Not -Throw
            }
        }
    }

    Context 'With the real region definitions' {

        It 'Resolves <Value> to <Expected>' -ForEach @(
            @{ Value = 'uksouth'; Expected = 'uksouth' }
            @{ Value = 'East US 2'; Expected = 'eastus2' }
            @{ Value = 'ae'; Expected = 'australiaeast' }
            @{ Value = 'spc'; Expected = 'spaincentral' }
            @{ Value = 'esc'; Expected = 'spaincentral' }
        ) {
            InModuleScope AzureCAF -Parameters @{ Value = $Value; Expected = $Expected } {
                (Resolve-CafRegion -Region $Value -WarningAction SilentlyContinue).Region | Should -Be $Expected
            }
        }

        It 'Generates names with the current slug when given a previous one' {
            Get-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Region 'esc' -WarningAction SilentlyContinue |
                Should -Match 'spc'
        }

        It 'Has no previous slug that is also a current slug' {
            InModuleScope AzureCAF {
                $Definitions = Get-CafRegionDefinition
                $Previous = $Definitions | Where-Object PreviousSlugs | ForEach-Object { $_.PreviousSlugs }
                $Previous | Where-Object { $_ -in $Definitions.Slug } | Should -BeNullOrEmpty
            }
        }
    }
}
