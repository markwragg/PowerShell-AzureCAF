BeforeAll {
    if (-not $env:BHProjectName) {
        $env:BHProjectName = (Get-ChildItem "$PSScriptRoot\..\..\*.psm1" -Recurse).BaseName
    }

    Get-Module $env:BHProjectName | Remove-Module -Force -ErrorAction Ignore
    Import-Module (Join-Path "$PSScriptRoot\..\.." $env:BHProjectName) -Force
}

Describe 'New-CafResourceName' {

    Context 'Basic name generation' {

        It 'Builds a name from prefix, slug and suffix joined with the default separator' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Suffix '01').Name |
                Should -Be 'contoso-vm-01'
        }

        It 'Supports multiple prefix and suffix values, in order' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso', 'prod' -Suffix '01', 'b').Name |
                Should -Be 'contoso-prod-vm-01-b'
        }

        It 'Uses no separator for resource types that do not permit dashes' {
            (New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -Suffix '01').Name |
                Should -Be 'contosost01'
        }

        It 'Accepts the ResourceType by pipeline from Get-CafResourceType' {
            (Get-CafResourceType -Slug 'kv' | New-CafResourceName -Prefix 'contoso').Name |
                Should -Be 'contoso-kv'
        }

        It 'Uses an explicit -Separator instead of the default' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Suffix '01' -Separator '_').Name |
                Should -Be 'contoso_vm_01'
        }
    }

    Context 'Result object shape' {

        It 'Returns a pscustomobject, not a bare string' {
            $Result = New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso'
            $Result | Should -BeOfType [System.Management.Automation.PSCustomObject]
        }

        It 'Includes Name, ResourceType, Resource and Slug' {
            $Result = New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso'
            $Result.Name | Should -Be 'contoso-vm'
            $Result.ResourceType | Should -Be 'Microsoft.Compute/virtualMachines'
            $Result.Resource | Should -Be 'Virtual machine'
            $Result.Slug | Should -Be 'vm'
        }

        It 'Leaves InstanceNumber and RandomSuffix $null when neither is in play' {
            $Result = New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso'
            $Result.InstanceNumber | Should -BeNullOrEmpty
            $Result.RandomSuffix | Should -BeNullOrEmpty
        }

        It 'Keeps each row traceable when batch-generating across different resource types' {
            $Items = @(
                [pscustomobject]@{ ResourceType = 'Microsoft.Compute/virtualMachines'; Prefix = 'contoso' }
                [pscustomobject]@{ Alias = 'kv'; Prefix = 'contoso' }
            )

            $Results = $Items | New-CafResourceName
            $Results[0].ResourceType | Should -Be 'Microsoft.Compute/virtualMachines'
            $Results[1].ResourceType | Should -Be 'Microsoft.KeyVault/vaults'
        }
    }

    Context 'Region' {

        It 'Resolves a region to its abbreviation and inserts it after any suffix' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Suffix '01' -Region 'eastus').Name |
                Should -Be 'contoso-vm-01-eus'
        }

        It 'Resolves a region given by display name' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Region 'East US').Name |
                Should -Be 'contoso-vm-eus'
        }

        It 'Accepts the slug itself as a region value' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Region 'eus').Name |
                Should -Be 'contoso-vm-eus'
        }

        It 'Resolves a short slug exactly rather than finding it ambiguous as a substring of other regions'' ARM names' {
            # 'ae' is Australia East's slug, but also a substring of 'canadaeast' and 'israelcentral' -
            # it must resolve to Australia East, not error as ambiguous.
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Region 'ae').Name |
                Should -Be 'contoso-vm-ae'
        }

        It 'Works with no explicit -Suffix' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Region 'eastus').Name |
                Should -Be 'contoso-vm-eus'
        }

        It 'Errors rather than silently dropping an unrecognized region' {
            { New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Region 'doesnotexist' -ErrorAction Stop } |
                Should -Throw
        }

        It 'Errors when -Region matches more than one region as a substring' {
            # 'us' is a substring of many ARM region names (eastus, westus, usgovarizona, etc).
            { New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Region 'us' -ErrorAction Stop } |
                Should -Throw
        }
    }

    Context 'Cleaning invalid characters' {

        It 'Strips characters that are not valid for the resource type by default' {
            (New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso-01!').Name |
                Should -Be 'contoso01st'
        }

        It 'Leaves invalid characters in place when -NoClean is specified, causing validation to fail' {
            { New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso-01!' -NoClean -ErrorAction Stop } |
                Should -Throw
        }
    }

    Context 'Casing' {

        It 'Converts the name to lowercase when the resource type requires it, with a warning' {
            $Result = New-CafResourceName -ResourceType 'Microsoft.AnalysisServices/servers' -Prefix 'CONTOSO' -WarningVariable warning
            $Result.Name | Should -Be 'contosoas'
            $warning | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Casing parameter' {

        It 'Leaves segments exactly as given when -Casing is not specified' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'Contoso', 'PROD').Name |
                Should -Be 'Contoso-PROD-vm'
        }

        It 'Converts -Prefix/-Suffix segments, and the resource type''s slug, to upper case' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Suffix '01' -Casing Upper).Name |
                Should -Be 'CONTOSO-VM-01'
        }

        It 'Converts -Prefix/-Suffix segments to lower case' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'CONTOSO' -Suffix 'B' -Casing Lower).Name |
                Should -Be 'contoso-vm-b'
        }

        It 'Converts -Prefix/-Suffix segments, and the resource type''s slug, to title case' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso prod' -Casing Title).Name |
                Should -Be 'Contoso Prod-Vm'
        }

        It 'Does not re-case an all-uppercase segment differently under Title casing (no acronym exception)' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'NYC' -Casing Title).Name |
                Should -Be 'Nyc-Vm'
        }

        It 'Re-cases the resource type''s own slug, same as -Prefix/-Suffix' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Casing Upper).Name |
                Should -Be 'CONTOSO-VM'
        }

        It 'Re-cases a resolved -Region abbreviation, same as -Prefix/-Suffix' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Region 'eastus' -Casing Upper).Name |
                Should -Be 'CONTOSO-VM-EUS'
        }

        It 'Leaves the returned Slug property as the canonical abbreviation regardless of -Casing' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Casing Upper).Slug |
                Should -Be 'vm'
        }

        It 'Is still overridden when the resource type requires an all-lowercase name' {
            $Result = New-CafResourceName -ResourceType 'Microsoft.AnalysisServices/servers' -Prefix 'contoso' -Casing Upper -WarningAction SilentlyContinue
            $Result.Name | Should -Be 'contosoas'
        }

        It 'Is still applied when -NoClean is specified' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Casing Upper -NoClean).Name |
                Should -Be 'CONTOSO-VM'
        }
    }

    Context 'Length trimming' {

        It 'Trims the name and warns when it exceeds the max length' {
            $LongPrefix = 'a' * 30
            New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix $LongPrefix -WarningVariable warning |
                Should -HaveCount 1 -Because 'a single trimmed result should be returned'
            $warning | Should -Not -BeNullOrEmpty
        }

        It 'Does not leave a trailing separator where the trim lands' {
            # 'x' * 23 + '-kv' trimmed to Key Vault's 24 characters would otherwise end in '-', which
            # fails validation.
            (New-CafResourceName -ResourceType 'Microsoft.KeyVault/vaults' -Prefix ('x' * 23) -WarningAction SilentlyContinue).Name |
                Should -Be ('x' * 23)
        }

        It 'Does not double up the separator before the instance number when the trim lands on one' {
            $Name = (New-CafResourceName -ResourceType 'Microsoft.Resources/resourceGroups' -Prefix ('a' * 85), 'bcd' -InstanceNumber 1 -WarningAction SilentlyContinue).Name
            $Name | Should -Be (('a' * 85) + '-001')
        }
    }

    Context 'Lowercase-only resource types' {

        It 'Generates a name Test-CafResourceName accepts for <ResourceType>' -ForEach @(
            @{ ResourceType = 'Microsoft.DataLakeStore/accounts' }
            @{ ResourceType = 'Microsoft.Kusto/clusters' }
            @{ ResourceType = 'Microsoft.PowerBIDedicated/capacities' }
        ) {
            $Name = (New-CafResourceName -ResourceType $ResourceType -Prefix 'Contoso' -WarningAction SilentlyContinue).Name
            $Name | Should -BeExactly $Name.ToLower()
            Test-CafResourceName -Name $Name -ResourceType $ResourceType -Quiet | Should -BeTrue
        }

        It 'Never returns a name that Test-CafResourceName rejects, for any resource type' {
            foreach ($Type in (Get-CafResourceType)) {
                $Result = New-CafResourceName -ResourceType $Type.ResourceType -Resource $Type.Resource -Prefix 'Contoso' -InstanceNumber 1 -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
                if ($Result) {
                    Test-CafResourceName -Name $Result.Name -ResourceType $Type.ResourceType -Resource $Type.Resource -Quiet |
                        Should -BeTrue -Because "'$($Result.Name)' was generated for $($Type.ResourceType) [$($Type.Resource)]"
                }
            }
        }
    }

    Context 'Instance number' {

        It 'Appends the instance number zero-padded to 3 digits by default' {
            $Result = New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -InstanceNumber 1
            $Result.Name | Should -Be 'contoso-vm-001'
            $Result.InstanceNumber | Should -Be 1
        }

        It 'Leaves a number that already meets the padding width as-is' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -InstanceNumber 123).Name |
                Should -Be 'contoso-vm-123'
        }

        It 'Supports a custom padding width' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -InstanceNumber 1 -InstanceNumberPadding 2).Name |
                Should -Be 'contoso-vm-01'
        }

        It 'Never truncates the instance number, even when the rest of the name would otherwise overflow' {
            $LongPrefix = 'a' * 30
            $Result = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix $LongPrefix -InstanceNumber 1 -WarningAction SilentlyContinue
            $Result.Name | Should -BeLike '*001'
            $Result.Name.Length | Should -Be 24
        }

        It 'Can be combined with a random suffix' {
            $Result = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -InstanceNumber 1 -RandomSuffixLength 4
            $Result.Name | Should -Match '^contosost001[a-z0-9]{4}$'
        }

        It 'Errors rather than silently dropping the instance number when there is no room for it' {
            # Microsoft.Synapse/workspaces/sqlPools has a 15 char max length and a 5 char slug ('syndp') -
            # reserving 10 chars for the instance number plus 10 for a random suffix leaves no room for it.
            { New-CafResourceName -ResourceType 'Microsoft.Synapse/workspaces/sqlPools' -InstanceNumber 1 -InstanceNumberPadding 10 -RandomSuffixLength 10 -ErrorAction Stop } |
                Should -Throw
        }
    }

    Context 'Count' {

        It 'Generates sequential instance numbers starting from 1 when -InstanceNumber is not specified' {
            $Results = New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -Count 3
            $Results | Should -HaveCount 3
            $Results.Name | Should -Be @('contoso-vm-001', 'contoso-vm-002', 'contoso-vm-003')
            $Results.InstanceNumber | Should -Be @(1, 2, 3)
        }

        It 'Starts the sequence from -InstanceNumber when specified' {
            $Results = New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -InstanceNumber 5 -Count 3
            $Results.Name | Should -Be @('contoso-vm-005', 'contoso-vm-006', 'contoso-vm-007')
        }

        It 'Returns a single result when -Count is not specified' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso').Name |
                Should -Be 'contoso-vm'
        }

        It 'Gives each generated name its own random suffix' {
            $Results = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 4 -Count 3
            $Results | Should -HaveCount 3
            ($Results.Name | Select-Object -Unique) | Should -HaveCount 3
            $Results.Name | ForEach-Object { $_ | Should -Match '^contosost\d{3}[a-z0-9]{4}$' }
        }

        It 'Produces the same sequence of random suffixes every time when -RandomSuffixSeed is specified' {
            $First = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 4 -Count 3 -RandomSuffixSeed 42
            $Second = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 4 -Count 3 -RandomSuffixSeed 42
            $First.Name | Should -Be $Second.Name
        }

        It 'Reserves room for the longest instance number in the sequence so the base name stays consistent' {
            $LongPrefix = 'a' * 30
            $Results = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix $LongPrefix -Count 3 -WarningAction SilentlyContinue
            $Results.Name | Should -Be @('aaaaaaaaaaaaaaaaaaaaa001', 'aaaaaaaaaaaaaaaaaaaaa002', 'aaaaaaaaaaaaaaaaaaaaa003')
            $Results.Name | ForEach-Object { $_.Length | Should -Be 24 }
        }
    }

    Context 'Random suffix' {

        It 'Appends the requested number of random characters' {
            (New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 6).Name |
                Should -Match '^contosost[a-z0-9]{6}$'
        }

        It 'Includes the random suffix as its own property' {
            $Result = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 4
            $Result.RandomSuffix | Should -Match '^[a-z0-9]{4}$'
            $Result.Name | Should -Be "contosost$($Result.RandomSuffix)"
        }

        It 'Never truncates the random suffix, even when the rest of the name would otherwise overflow' {
            $LongPrefix = 'a' * 30
            $Result = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix $LongPrefix -RandomSuffixLength 6 -WarningAction SilentlyContinue
            $Result.Name.Length | Should -Be 24
            $Result.Name.Substring(18) | Should -Match '^[a-z0-9]{6}$'
        }

        It 'Is always lowercase, even for a resource type that otherwise allows uppercase' {
            # Microsoft.Compute/virtualMachines has Lowercase = false, but the random suffix is for
            # uniqueness, not communication, so it's kept lowercase-only regardless.
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed 1).Name |
                Should -Match '^contoso-vm-[a-z0-9]{8}$'
        }

        It 'Errors rather than silently dropping the random suffix when there is no room for it' {
            # Microsoft.Synapse/workspaces/sqlPools has a 15 char max length and a 5 char slug ('syndp') -
            # a 12 character random suffix leaves no room for the slug, let alone a prefix.
            { New-CafResourceName -ResourceType 'Microsoft.Synapse/workspaces/sqlPools' -RandomSuffixLength 12 -ErrorAction Stop } |
                Should -Throw
        }

        It 'Produces the same random suffix every time when -RandomSuffixSeed is specified' {
            $First = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed 42
            $Second = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed 42
            $First.Name | Should -Be $Second.Name
        }

        It 'Produces different random suffixes for different seeds' {
            $First = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed 1
            $Second = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed 2
            $First.Name | Should -Not -Be $Second.Name
        }

        # Pinned values: a seeded name is part of the version contract, so these may only change in a
        # major release. They also catch a platform or PowerShell version that hashes differently.
        It 'Generates the documented name for a seeded suffix' {
            (New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Suffix 'contoso', 'prod' -RandomSuffixLength 6 -RandomSuffixSeed 456).Name |
                Should -BeExactly 'stcontosoprod13ggwq'
        }

        It 'Generates the documented names for a seeded -Count batch' {
            (New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 4 -Count 3 -RandomSuffixSeed 42).Name |
                Should -BeExactly @('contosost0014xw7', 'contosost0024s5w', 'contosost003xe46')
        }

        It 'Gives different resource types different suffixes from the same seed' {
            $Storage = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Suffix 'contoso', 'prod' -RandomSuffixLength 6 -RandomSuffixSeed 456
            $KeyVault = New-CafResourceName -ResourceType 'Microsoft.KeyVault/vaults' -Suffix 'contoso', 'prod' -RandomSuffixLength 6 -RandomSuffixSeed 456
            $Storage.RandomSuffix | Should -Not -Be $KeyVault.RandomSuffix
        }

        It 'Gives names that differ only in prefix or suffix different suffixes from the same seed' {
            $First = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Suffix 'contoso', 'prod' -RandomSuffixLength 6 -RandomSuffixSeed 456
            $Second = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Suffix 'fabrikam', 'dev' -RandomSuffixLength 6 -RandomSuffixSeed 456
            $First.RandomSuffix | Should -Not -Be $Second.RandomSuffix
        }

        It 'Accepts a string seed, such as a resource group ID' {
            $Seed = '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-contoso'
            $First = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed $Seed
            $Second = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed $Seed
            $Other = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed "$Seed-2"
            $First.Name | Should -Match '^contosost[a-z0-9]{8}$'
            $First.Name | Should -Be $Second.Name
            $First.Name | Should -Not -Be $Other.Name
        }

        It 'Treats a number seed and the same number as a string alike' {
            (New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 6 -RandomSuffixSeed 42).Name |
                Should -Be (New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 6 -RandomSuffixSeed '42').Name
        }

        It 'Gives the same seeded suffix whatever the -Casing' {
            $Plain = New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed 42
            $Upper = New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed 42 -Casing Upper
            $Upper.RandomSuffix | Should -BeExactly $Plain.RandomSuffix
        }

        It 'Generates a seeded suffix of the longest allowed length' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -RandomSuffixLength 24 -RandomSuffixSeed 42).RandomSuffix |
                Should -Match '^[a-z0-9]{24}$'
        }

        It 'Does not carry a piped -RandomSuffixSeed over to a later object without one' {
            $Results = @(
                [pscustomobject]@{ Alias = 'kv'; Prefix = 'contoso'; RandomSuffixLength = 8; RandomSuffixSeed = '42' }
                [pscustomobject]@{ Alias = 'kv'; Prefix = 'contoso'; RandomSuffixLength = 8 }
            ) | New-CafResourceName
            $Results[1].Name | Should -Not -Be $Results[0].Name
        }

        It 'Treats an empty piped -RandomSuffixSeed as not given' {
            $Result = [pscustomobject]@{
                ResourceType       = 'Microsoft.KeyVault/vaults'
                Prefix             = 'contoso'
                RandomSuffixLength = 4
                RandomSuffixSeed   = ''
            } | New-CafResourceName
            $Result.Name | Should -Match '^contoso-kv-[a-z0-9]{4}$'
        }

        It 'Ignores -RandomSuffixSeed when -RandomSuffixLength is not specified' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -RandomSuffixSeed 42).Name |
                Should -Be 'contoso-vm'
        }

        It 'Accepts -RandomSuffixLength via its -Rsl alias' {
            (New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -Rsl 6).Name |
                Should -Match '^contosost[a-z0-9]{6}$'
        }

        It 'Accepts -RandomSuffixSeed via its -Rss alias' {
            $First = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 8 -Rss 42
            $Second = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 8 -RandomSuffixSeed 42
            $First.Name | Should -Be $Second.Name
        }

        It 'Accepts -InstanceNumber via its -In alias' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -In 1).Name |
                Should -Be 'contoso-vm-001'
        }

        It 'Accepts -InstanceNumberPadding via its -Inp alias' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -InstanceNumber 1 -Inp 2).Name |
                Should -Be 'contoso-vm-01'
        }
    }

    Context 'Resource type resolution' {

        It 'Errors for an unknown resource type' {
            { New-CafResourceName -ResourceType 'Microsoft.DoesNotExist/thing' -ErrorAction Stop } | Should -Throw
        }

        It 'Errors when the resource type is ambiguous and -Resource is not specified' {
            { New-CafResourceName -ResourceType 'Microsoft.Web/sites' -ErrorAction Stop } | Should -Throw
        }

        It 'Resolves an ambiguous resource type when -Resource is specified' {
            (New-CafResourceName -ResourceType 'Microsoft.Web/sites' -Resource 'Function app' -Prefix 'contoso').Name |
                Should -Be 'contoso-func'
        }

        It 'Errors when -Resource does not match any candidate for the resource type' {
            { New-CafResourceName -ResourceType 'Microsoft.Web/sites' -Resource 'Does not exist' -ErrorAction Stop } | Should -Throw
        }

        It 'Resolves an ambiguous resource type when -Alias is specified' {
            (New-CafResourceName -ResourceType 'Microsoft.Web/sites' -Alias 'func' -Prefix 'contoso').Name |
                Should -Be 'contoso-func'
        }

        It 'Errors when -Alias does not match any candidate for the resource type' {
            { New-CafResourceName -ResourceType 'Microsoft.Web/sites' -Alias 'doesnotexist' -ErrorAction Stop } | Should -Throw
        }

        It 'Errors rather than silently ignoring an -Alias that conflicts with an already-unambiguous -ResourceType' {
            { New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Alias 'vmss' -ErrorAction Stop } | Should -Throw
        }
    }

    Context 'Resolving by alias' {

        It 'Resolves the resource type from -Alias' {
            (New-CafResourceName -Alias 'vmss' -Prefix 'contoso').Name |
                Should -Be 'contoso-vmss'
        }

        It 'Resolves the resource type from the -Slug alias' {
            (New-CafResourceName -Slug 'vmss' -Prefix 'contoso').Name |
                Should -Be 'contoso-vmss'
        }

        It 'Errors for an unknown alias' {
            { New-CafResourceName -Alias 'doesnotexist' -ErrorAction Stop } | Should -Throw
        }

        It 'Errors when the alias is ambiguous and -Resource is not specified' {
            # 'afd' is used by both Microsoft.Cdn/profiles and Microsoft.Network/frontDoors.
            { New-CafResourceName -Alias 'afd' -ErrorAction Stop } | Should -Throw
        }

        It 'Resolves an ambiguous alias when -Resource is specified' {
            (New-CafResourceName -Alias 'afd' -Resource 'classic' -Prefix 'contoso').Name |
                Should -Be 'contoso-afd'
        }

        It '-ResourceType takes precedence when both -ResourceType and -Alias are specified and agree' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Alias 'vm' -Prefix 'contoso').Name |
                Should -Be 'contoso-vm'
        }
    }

    Context 'Resolving by -Resource alone' {

        It 'Resolves the resource type from a unique -Resource friendly name' {
            (New-CafResourceName -Resource 'Key vault' -Prefix 'contoso').Name |
                Should -Be 'contoso-kv'
        }

        It 'Matches -Resource as a substring when used alone' {
            (New-CafResourceName -Resource 'Function' -Prefix 'contoso').Name |
                Should -Be 'contoso-func'
        }

        It 'Errors for an unknown -Resource value' {
            { New-CafResourceName -Resource 'Does not exist' -ErrorAction Stop } | Should -Throw
        }

        It 'Errors and suggests -ResourceType when a -Resource substring matches more than one resource type' {
            # 'vault' matches both 'Key vault' and 'Recovery Services vault'.
            { New-CafResourceName -Resource 'vault' -ErrorAction Stop } | Should -Throw
        }

        It 'Errors when none of -ResourceType, -Alias, -Resource or -TerraformResourceType are specified' {
            { New-CafResourceName -Prefix 'contoso' -ErrorAction Stop } | Should -Throw
        }
    }

    Context 'Resolving by Terraform resource type' {

        It 'Resolves the resource type from -TerraformResourceType' {
            (New-CafResourceName -TerraformResourceType 'azurerm_storage_account' -Prefix 'contoso').Name |
                Should -Be 'contosost'
        }

        It 'Resolves the resource type from the -Tf alias' {
            (New-CafResourceName -Tf 'azurerm_storage_account' -Prefix 'contoso').Name |
                Should -Be 'contosost'
        }

        It 'Matches -TerraformResourceType as a substring' {
            (New-CafResourceName -TerraformResourceType 'storage_account' -Prefix 'contoso').Name |
                Should -Be 'contosost'
        }

        It 'Errors for an unknown -TerraformResourceType value' {
            { New-CafResourceName -TerraformResourceType 'azurerm_does_not_exist' -ErrorAction Stop } | Should -Throw
        }

        It 'Includes TerraformResourceType on the returned object' {
            (New-CafResourceName -TerraformResourceType 'azurerm_storage_account' -Prefix 'contoso').TerraformResourceType |
                Should -Be 'azurerm_storage_account'
        }

        It 'Returns a $null TerraformResourceType when resolved by a resource type with no Terraform equivalent' {
            (New-CafResourceName -ResourceType 'Microsoft.Blockchain/blockchainMembers' -Prefix 'contoso').TerraformResourceType |
                Should -BeNullOrEmpty
        }

        It 'Resolves by any one of several real Terraform equivalents, and returns all of them on the result' {
            $Result = New-CafResourceName -TerraformResourceType 'azurerm_windows_virtual_machine' -Prefix 'contoso'
            $Result.Name | Should -Be 'contoso-vm'
            $Result.TerraformResourceType | Should -Be @('azurerm_linux_virtual_machine', 'azurerm_windows_virtual_machine')
        }
    }

    Context 'Partial matching' {

        It 'Matches -ResourceType as a substring when there is no exact match' {
            (New-CafResourceName -ResourceType 'KeyVault/vaults' -Prefix 'contoso' -Suffix '01').Name |
                Should -Be 'contoso-kv-01'
        }

        It 'Prefers an exact ResourceType match over a partial one, even when the exact value is also a substring of another resource type' {
            # 'Microsoft.Compute/virtualMachines' is (case-insensitively) a substring of
            # 'Microsoft.Compute/virtualMachineScaleSets' too ('machineS' matches 'machines'), so the
            # exact match must win rather than reporting this as ambiguous.
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso').Name |
                Should -Be 'contoso-vm'
        }

        It 'Matches -Resource as a substring' {
            (New-CafResourceName -ResourceType 'Microsoft.Web/sites' -Resource 'Function' -Prefix 'contoso').Name |
                Should -Be 'contoso-func'
        }
    }

    Context 'Batch generation via pipeline' {

        It 'Generates a name per piped object, binding ResourceType/Alias/Prefix/Suffix by property name' {
            $Items = @(
                [pscustomobject]@{ ResourceType = 'Microsoft.Compute/virtualMachines'; Prefix = 'contoso', 'web'; Suffix = '01' }
                [pscustomobject]@{ Alias = 'kv'; Prefix = 'contoso' }
            )

            $Results = $Items | New-CafResourceName
            $Results | Should -HaveCount 2
            $Results[0].Name | Should -Be 'contoso-web-vm-01'
            $Results[1].Name | Should -Be 'contoso-kv'
        }

        It 'Binds InstanceNumber, RandomSuffixLength and RandomSuffixSeed by property name' {
            $Item = [pscustomobject]@{
                ResourceType       = 'Microsoft.Storage/storageAccounts'
                Prefix             = 'contoso'
                RandomSuffixLength = 4
                RandomSuffixSeed   = 42
            }

            $Result = $Item | New-CafResourceName
            $DirectResult = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 4 -RandomSuffixSeed 42
            $Result.Name | Should -Be $DirectResult.Name
        }

        It 'Does not carry a property bound from one piped object over to the next object that lacks it' {
            $Items = @(
                [pscustomobject]@{ Alias = 'kv'; Prefix = 'contoso'; Suffix = 'one'; Region = 'westus'; InstanceNumber = 5 }
                [pscustomobject]@{ Alias = 'kv'; Prefix = 'contoso' }
            )

            $Results = $Items | New-CafResourceName
            $Results[0].Name | Should -Be 'contoso-kv-one-wus-005'
            $Results[1].Name | Should -Be 'contoso-kv'
            $Results[1].InstanceNumber | Should -BeNullOrEmpty
        }

        It 'Does not carry the previous row''s region over to a row with an empty Region' {
            $Results = 'Alias,Prefix,Region', 'kv,a,westus', 'kv,b,' | ConvertFrom-Csv | New-CafResourceName
            $Results.Name | Should -Be 'a-kv-wus', 'b-kv'
        }

        It 'Accepts a piped Get-CafResourceType result whose TerraformResourceType is <Case>' -ForEach @(
            @{ Case = '$null'; ResourceType = 'Microsoft.KeyVault/managedHSMs'; Expected = 'contoso-kvmhsm' }
            @{ Case = 'several values'; ResourceType = 'Microsoft.Compute/virtualMachines'; Expected = 'contoso-vm' }
            @{ Case = 'a single value'; ResourceType = 'Microsoft.KeyVault/vaults'; Expected = 'contoso-kv' }
        ) {
            $Result = Get-CafResourceType -ResourceType $ResourceType | New-CafResourceName -Prefix 'contoso' -WarningVariable Warn
            $Result.Name | Should -Be $Expected
            $Warn | Should -BeNullOrEmpty
        }

        It 'Accepts every Get-CafResourceType result without a parameter binding error' {
            $null = Get-CafResourceType | New-CafResourceName -Prefix 'contoso' -ErrorVariable Err -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            # The only errors are for the resource types whose names aren't generated (e.g. DNS zones).
            $Expected = @((Get-CafResourceType | Where-Object NoConventionReason).ResourceType)
            $Expected.Count | Should -BeGreaterThan 0
            @($Err | ForEach-Object { $_.TargetObject }) | Should -Be $Expected
        }

        It 'Treats empty CSV cells as not given' {
            $Results = 'ResourceType,Alias,Resource,TerraformResourceType,Prefix', ',kv,,,a', 'Microsoft.Compute/virtualMachines,,,,b', ',,,azurerm_storage_account,c' |
                ConvertFrom-Csv | New-CafResourceName
            $Results.Name | Should -Be 'a-kv', 'b-vm', 'cst'
        }

        It 'Round-trips an Export-CafResourceType CSV, whose TerraformResourceType values are joined with ''; ''' {
            $CsvPath = Join-Path $TestDrive 'export.csv'
            Get-CafResourceType -ResourceType 'Microsoft.Compute/virtualMachines' | Export-CafResourceType -Path $CsvPath
            $Row = Import-Csv -Path $CsvPath
            $Row.TerraformResourceType | Should -Match '; '

            ($Row | Select-Object TerraformResourceType | New-CafResourceName -Prefix 'contoso').Name | Should -Be 'contoso-vm'
        }

        It 'Writes an error when a piped object identifies no resource type' {
            $null = [pscustomobject]@{ TerraformResourceType = $null; Prefix = 'contoso' } |
                New-CafResourceName -ErrorVariable Err -ErrorAction SilentlyContinue
            $Err[0] | Should -Match 'Specify -ResourceType, -Alias, -Resource or -TerraformResourceType'
        }

        It 'Falls back to the convention file for a piped object that lacks a property an earlier object had' {
            $PipelineConventionPath = Join-Path $TestDrive 'pipeline-convention.json'
            @{ Suffix = @('app'); Region = 'eastus' } | ConvertTo-Json | Set-Content -Path $PipelineConventionPath

            $Items = @(
                [pscustomobject]@{ Alias = 'kv'; Suffix = 'one'; Region = 'westus' }
                [pscustomobject]@{ Alias = 'kv' }
            )

            ($Items | New-CafResourceName -ConventionPath $PipelineConventionPath).Name |
                Should -Be 'kv-one-wus', 'kv-app-eus'
        }
    }

    Context 'Resource types whose names aren''t generated' {

        It 'Writes an error naming the reason, and no result, for <ResourceType>' -ForEach @(
            @{ ResourceType = 'Microsoft.Network/dnsZones'; Reason = 'domain name' }
            @{ ResourceType = 'Microsoft.Network/privateDnsZones'; Reason = 'privatelink\.blob\.core\.windows\.net' }
            @{ ResourceType = 'Microsoft.OperationsManagement/solutions'; Reason = 'SolutionType\(WorkspaceName\)' }
        ) {
            $Result = New-CafResourceName -ResourceType $ResourceType -Prefix 'contoso' -ErrorVariable Err -ErrorAction SilentlyContinue
            $Result | Should -BeNullOrEmpty
            $Err | Should -HaveCount 1
            $Err[0] | Should -Match "Names for $([regex]::Escape($ResourceType)) .* aren't generated\."
            $Err[0] | Should -Match $Reason
            $Err[0].CategoryInfo.Category | Should -Be 'InvalidOperation'
        }

        It 'Refuses them however they are identified' {
            $null = New-CafResourceName -Alias 'pdnsz' -ErrorVariable Err -ErrorAction SilentlyContinue
            $null = New-CafResourceName -TerraformResourceType 'azurerm_dns_zone' -ErrorVariable +Err -ErrorAction SilentlyContinue
            $Err | Should -HaveCount 2
            $Err | ForEach-Object { $_ | Should -Match "aren't generated" }
        }

        It 'Carries on with the rest of a piped batch' {
            $Results = 'Alias,Prefix', 'kv,a', 'dnsz,b', 'vm,c' | ConvertFrom-Csv |
                New-CafResourceName -ErrorVariable Err -ErrorAction SilentlyContinue
            $Results.Name | Should -Be 'a-kv', 'c-vm'
            $Err | Should -HaveCount 1
        }
    }

    Context 'Naming convention profile' {

        BeforeAll {
            $ConventionPath = Join-Path $TestDrive 'convention.json'
            @{
                Prefix                = @('contoso', 'prod')
                InstanceNumberPadding = 2
                RandomSuffixLength    = 4
            } | ConvertTo-Json | Set-Content -Path $ConventionPath
        }

        It 'Applies every default from the convention file when nothing is specified explicitly' {
            # Prefix, InstanceNumberPadding (2, not the default 3) and RandomSuffixLength (4) all come
            # from the convention file here - only -InstanceNumber itself is passed explicitly.
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -ConventionPath $ConventionPath -InstanceNumber 1 -RandomSuffixSeed 1).Name |
                Should -Be 'contoso-prod-vm-01-k79o'
        }

        It 'Lets an explicit parameter override the convention file' {
            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'fabrikam' -ConventionPath $ConventionPath -InstanceNumber 1 -RandomSuffixSeed 1).Name |
                Should -Be 'fabrikam-vm-01-d0yo'
        }

        It 'Honors an empty-string Separator from the convention file instead of falling back to the default' {
            $NoSeparatorPath = Join-Path $TestDrive 'no-separator-convention.json'
            @{ Separator = '' } | ConvertTo-Json | Set-Content -Path $NoSeparatorPath

            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -ConventionPath $NoSeparatorPath).Name |
                Should -Be 'contosovm'
        }

        It 'Errors clearly when the convention file does not exist' {
            { New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -ConventionPath (Join-Path $TestDrive 'missing.json') -ErrorAction Stop } |
                Should -Throw
        }

        It 'Errors clearly when the convention file is not valid JSON' {
            $BadPath = Join-Path $TestDrive 'bad-convention.json'
            Set-Content -Path $BadPath -Value 'not json'
            { New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -ConventionPath $BadPath -ErrorAction Stop } |
                Should -Throw
        }

        It 'Errors when the convention file has an InstanceNumberPadding of 0, rather than silently ignoring it' {
            $ZeroPaddingPath = Join-Path $TestDrive 'zero-padding-convention.json'
            @{ InstanceNumberPadding = 0 } | ConvertTo-Json | Set-Content -Path $ZeroPaddingPath

            { New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -ConventionPath $ZeroPaddingPath -InstanceNumber 1 -ErrorAction Stop } |
                Should -Throw 'InstanceNumberPadding from the naming convention must be between 1 and 10, but was 0.'
        }

        It 'Errors when the convention file has an out-of-range InstanceNumberPadding' {
            # New-CafNamingConvention's own -InstanceNumberPadding is range-validated, but a hand-edited
            # (or older/foreign) convention file isn't, so New-CafResourceName must catch it too.
            $BadPaddingPath = Join-Path $TestDrive 'bad-padding-convention.json'
            @{ InstanceNumberPadding = 11 } | ConvertTo-Json | Set-Content -Path $BadPaddingPath

            { New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -ConventionPath $BadPaddingPath -ErrorAction Stop } |
                Should -Throw 'InstanceNumberPadding from the naming convention must be between 1 and 10, but was 11.'
        }

        It 'Errors when the convention file has an out-of-range RandomSuffixLength' {
            $BadRslPath = Join-Path $TestDrive 'bad-rsl-convention.json'
            @{ RandomSuffixLength = 25 } | ConvertTo-Json | Set-Content -Path $BadRslPath

            { New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -ConventionPath $BadRslPath -ErrorAction Stop } |
                Should -Throw 'RandomSuffixLength from the naming convention must be between 0 and 24, but was 25.'
        }

        It 'Falls back to -Casing from the convention file when not specified explicitly' {
            $CasingPath = Join-Path $TestDrive 'casing-convention.json'
            @{ Casing = 'Upper' } | ConvertTo-Json | Set-Content -Path $CasingPath

            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -ConventionPath $CasingPath).Name |
                Should -Be 'CONTOSO-VM'
        }

        It 'Lets an explicit -Casing override the convention file' {
            $CasingPath = Join-Path $TestDrive 'casing-override-convention.json'
            @{ Casing = 'Upper' } | ConvertTo-Json | Set-Content -Path $CasingPath

            (New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -ConventionPath $CasingPath -Casing Lower).Name |
                Should -Be 'contoso-vm'
        }

        It 'Errors when the convention file has an invalid Casing value' {
            # New-CafNamingConvention's own -Casing is ValidateSet-constrained, but a hand-edited (or
            # older/foreign) convention file isn't, so New-CafResourceName must catch it too.
            $BadCasingPath = Join-Path $TestDrive 'bad-casing-convention.json'
            @{ Casing = 'Diagonal' } | ConvertTo-Json | Set-Content -Path $BadCasingPath

            { New-CafResourceName -ResourceType 'Microsoft.Compute/virtualMachines' -Prefix 'contoso' -ConventionPath $BadCasingPath -ErrorAction Stop } |
                Should -Throw "Casing from the naming convention must be one of 'None', 'Lower', 'Upper' or 'Title', but was 'Diagonal'."
        }
    }

    Context '-Verbose trace' {

        It 'Emits verbose output describing the length budget without affecting the result' {
            $VerboseOutput = New-CafResourceName -ResourceType 'Microsoft.Storage/storageAccounts' -Prefix 'contoso' -RandomSuffixLength 4 -RandomSuffixSeed 1 -Verbose 4>&1
            $Result = $VerboseOutput | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] }
            $Verbose = $VerboseOutput | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }

            $Result.Name | Should -Be 'contososted4w'
            $Verbose.Count | Should -BeGreaterThan 0
            ($Verbose.Message -join ' ') | Should -Match 'Reserving'
        }
    }
}
