BeforeAll {
    if (-not $env:BHProjectName) {
        $env:BHProjectName = (Get-ChildItem "$PSScriptRoot\..\..\*.psm1" -Recurse).BaseName
    }

    Get-Module $env:BHProjectName | Remove-Module -Force -ErrorAction Ignore
    Import-Module (Join-Path "$PSScriptRoot\..\.." $env:BHProjectName) -Force
}

Describe 'Select-CafSlugMatch' {

    Context 'With controlled resource definitions' {

        BeforeAll {
            $Items = @(
                [pscustomobject]@{ ResourceType = 'Microsoft.Compute/virtualMachines'; Resource = 'Virtual machine'; Slug = 'vm' }
                [pscustomobject]@{ ResourceType = 'Microsoft.Compute/virtualMachineScaleSets'; Resource = 'Virtual machine scale set'; Slug = 'vmss' }
                [pscustomobject]@{ ResourceType = 'Microsoft.OperationalInsights/clusters'; Resource = 'Log Analytics dedicated cluster'; Slug = 'lac'; PreviousSlugs = @('opic', 'oic') }
                [pscustomobject]@{ ResourceType = 'Microsoft.Example/reassigned'; Resource = 'Reassigned slug owner'; Slug = 'new'; PreviousSlugs = @('vm') }
            )
        }

        It 'Matches a current slug exactly before trying a substring' {
            InModuleScope AzureCAF -Parameters @{ Items = $Items } {
                $Result = @(Select-CafSlugMatch -InputObject $Items -Value 'vm' -WarningVariable Warnings -WarningAction SilentlyContinue)
                $Result.Count | Should -Be 1
                $Result[0].ResourceType | Should -Be 'Microsoft.Compute/virtualMachines'
                $Warnings | Should -BeNullOrEmpty
            }
        }

        It 'Prefers a current slug over the same value in another entry''s PreviousSlugs' {
            InModuleScope AzureCAF -Parameters @{ Items = $Items } {
                $Result = @(Select-CafSlugMatch -InputObject $Items -Value 'vm' -WarningAction SilentlyContinue)
                $Result.ResourceType | Should -Not -Contain 'Microsoft.Example/reassigned'
            }
        }

        It 'Falls back to an exact match on <Value> in PreviousSlugs' -ForEach @(
            @{ Value = 'opic' }
            @{ Value = 'oic' }
            @{ Value = 'OPIC' }
        ) {
            InModuleScope AzureCAF -Parameters @{ Items = $Items; Value = $Value } {
                $Result = @(Select-CafSlugMatch -InputObject $Items -Value $Value -WarningAction SilentlyContinue)
                $Result.Count | Should -Be 1
                $Result[0].Slug | Should -Be 'lac'
            }
        }

        It 'Warns with the current slug when it matches a previous one' {
            InModuleScope AzureCAF -Parameters @{ Items = $Items } {
                $null = Select-CafSlugMatch -InputObject $Items -Value 'opic' -WarningVariable Warnings -WarningAction SilentlyContinue
                $Warnings | Should -HaveCount 1
                "$Warnings" | Should -Match "'opic' is a previous abbreviation for Microsoft.OperationalInsights/clusters"
                "$Warnings" | Should -Match "now uses 'lac'"
            }
        }

        It 'Never matches a previous slug as a substring' {
            InModuleScope AzureCAF -Parameters @{ Items = $Items } {
                @(Select-CafSlugMatch -InputObject $Items -Value 'opi' -WarningAction SilentlyContinue).Count | Should -Be 0
            }
        }

        It 'Returns nothing for an unknown slug' {
            InModuleScope AzureCAF -Parameters @{ Items = $Items } {
                @(Select-CafSlugMatch -InputObject $Items -Value 'zzz' -WarningAction SilentlyContinue).Count | Should -Be 0
            }
        }
    }

    Context 'With the real resource definitions' {

        It 'Resolves the retired ''opic'' alias to the Log Analytics dedicated cluster' {
            $Name = Get-CafResourceName -Alias opic -Prefix contoso -WarningAction SilentlyContinue
            $Name | Should -Be 'contoso-lac'
        }

        It 'Finds the Log Analytics dedicated cluster from Get-CafResourceType -Alias opic' {
            $Result = Get-CafResourceType -Alias opic -WarningAction SilentlyContinue
            $Result.ResourceType | Should -Be 'Microsoft.OperationalInsights/clusters'
            $Result.Slug | Should -Be 'lac'
        }

        It 'Has no previous slug that is also a current slug' {
            InModuleScope AzureCAF {
                $Definitions = @(Get-CafResourceDefinition)
                $Current = $Definitions.Slug
                $Previous = $Definitions | Where-Object PreviousSlugs | ForEach-Object { $_.PreviousSlugs }
                $Previous | Where-Object { $_ -in $Current } | Should -BeNullOrEmpty
            }
        }
    }
}
