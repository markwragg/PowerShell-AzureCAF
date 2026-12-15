function Select-CafTerraformMatch {
    <#
    .SYNOPSIS
        Filters resource definitions to those matching any of one or more Terraform resource types.
    .DESCRIPTION
        Runs Select-CafMatch on the TerraformResourceType property once per value (so each value is
        matched exactly first, and as a substring only if nothing matches it exactly) and returns every
        definition matched by any of them, once each, in their original order. Used for a
        -TerraformResourceType value piped in from Get-CafResourceType, which holds every Terraform
        resource type of a definition, such as a virtual machine's Linux and Windows variants.
    .PARAMETER InputObject
        The resource definitions to filter.
    .PARAMETER Value
        The Terraform resource types to match, e.g. 'azurerm_linux_virtual_machine'.
    .EXAMPLE
        Select-CafTerraformMatch -InputObject (Get-CafResourceDefinition) -Value 'azurerm_linux_web_app', 'azurerm_windows_web_app'

        Returns the Web app entry.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]
        $InputObject,

        [Parameter(Mandatory)]
        [string[]]
        $Value
    )

    $matched = @(foreach ($item in $Value) {
            Select-CafMatch -InputObject $InputObject -Property TerraformResourceType -Value $item
        })

    # By reference, so two entries with identical properties are never merged into one.
    @($InputObject.Where({
                $definition = $_
                $matched.Where({ [object]::ReferenceEquals($_, $definition) }, 'First').Count -gt 0
            }))
}
