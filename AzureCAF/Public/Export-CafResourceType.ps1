function Export-CafResourceType {
    <#
    .SYNOPSIS
        Exports the Cloud Adoption Framework naming rules for one or more resource types to a CSV,
        Markdown or JSON file.
    .DESCRIPTION
        Writes the ResourceType/Resource/Slug/TerraformResourceType/Scope/length/casing fields from
        Get-CafResourceType to a CSV, Markdown or JSON file (format chosen from -Path's extension), to
        share outside PowerShell. Accepts the same objects on the pipeline to export a filtered subset;
        defaults to every resource type if nothing is piped in. In CSV and Markdown, TerraformResourceType
        is joined with '; ' when a resource type has more than one real azurerm equivalent (e.g. a VM's
        Linux/Windows variants), since neither format's cells hold a list natively.

        JSON is for other tools to read, such as a Bicep template's loadJsonContent(). It's an array
        with one object per resource type, with the same properties plus NoConventionReason (null when
        names can be generated). TerraformResourceType is always an array there, empty when Terraform
        doesn't model the resource type distinctly, so readers don't need to handle a string, an array
        and null. The file is written as UTF-8 without a byte order mark. A .jsonc -Path gets the same
        plain JSON, which is also valid JSON with comments.
    .PARAMETER Path
        Where to write the export. Must end in .csv, .md, .markdown, .json or .jsonc.
    .PARAMETER InputObject
        Resource type definitions to export, as returned by Get-CafResourceType. Defaults to every
        resource type the module knows about (equivalent to piping in `Get-CafResourceType`) if nothing is
        supplied.
    .PARAMETER Force
        Overwrite -Path if it already exists.
    .EXAMPLE
        Export-CafResourceType -Path ./resource-types.md

        Writes a Markdown table of every resource type the module knows about.
    .EXAMPLE
        Get-CafResourceType -ResourceType *storage* | Export-CafResourceType -Path ./storage-types.csv

        Exports just the storage-related resource types to CSV.
    .EXAMPLE
        Export-CafResourceType -Path ./caf-resource-types.json

        Writes every resource type to JSON, for a Bicep template to read with
        loadJsonContent('caf-resource-types.json') and look up an abbreviation with
        first(filter(types, t => t.ResourceType == 'Microsoft.Storage/storageAccounts')).Slug.
    .LINK
        https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-abbreviations
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]
        $Path,

        [Parameter(ValueFromPipeline)]
        [object[]]
        $InputObject,

        [switch]
        $Force
    )

    begin {
        $Items = [System.Collections.Generic.List[object]]::new()
    }

    process {
        foreach ($Item in $InputObject) {
            $Items.Add($Item)
        }
    }

    end {
        $Extension = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()

        if ($Extension -notin '.csv', '.md', '.markdown', '.json', '.jsonc') {
            Write-Error "'$Path' must end in .csv, .md, .markdown, .json or .jsonc."
            return
        }

        if ($Items.Count -eq 0) {
            $Items.AddRange(@(Get-CafResourceType))
        }

        if ((Test-Path -Path $Path) -and -not $Force) {
            Write-Error "'$Path' already exists. Specify -Force to overwrite it."
            return
        }

        if (-not $PSCmdlet.ShouldProcess($Path, "Export $($Items.Count) resource type(s)")) {
            return
        }

        $Properties = 'ResourceType', 'Resource', 'Slug', 'TerraformResourceType', 'Scope', 'MinLength', 'MaxLength', 'Lowercase', 'Dashes'

        # Plain JSON is also valid JSONC, so .jsonc gets the same output.
        if ($Extension -in '.json', '.jsonc') {
            $JsonItems = foreach ($Item in $Items) {
                [pscustomobject][ordered]@{
                    ResourceType          = $Item.ResourceType
                    Resource              = $Item.Resource
                    Slug                  = $Item.Slug
                    # Always an array, so readers don't need to handle a string, an array and null.
                    TerraformResourceType = @($Item.TerraformResourceType | Where-Object { $_ })
                    Scope                 = $Item.Scope
                    MinLength             = $Item.MinLength
                    MaxLength             = $Item.MaxLength
                    Lowercase             = $Item.Lowercase
                    Dashes                = $Item.Dashes
                    NoConventionReason    = if ($Item.NoConventionReason) { $Item.NoConventionReason } else { $null }
                }
            }

            # -InputObject rather than the pipeline, so a single item is still written as an array.
            $Json = ConvertTo-Json -InputObject @($JsonItems) -Depth 3
            # Set-Content writes ANSI on Windows PowerShell and UTF-8 with a BOM if asked; write UTF-8
            # without a BOM on both, which is what most JSON readers expect.
            $FullPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
            [System.IO.File]::WriteAllText($FullPath, $Json, [System.Text.UTF8Encoding]::new($false))

            Get-Item -Path $Path
            return
        }

        # TerraformResourceType is a single string for most resource types, but an array for the
        # handful where more than one real azurerm resource applies (e.g. a VM's Linux/Windows
        # variants) - joined here so both export formats get a readable, delimited cell instead of
        # Export-Csv's literal 'System.Object[]' or Markdown's default space-joined interpolation.
        $ExportItems = $Items | Select-Object -Property $Properties | ForEach-Object {
            $_.TerraformResourceType = $_.TerraformResourceType -join '; '
            $_
        }

        if ($Extension -eq '.csv') {
            $ExportItems | Export-Csv -Path $Path -NoTypeInformation
        }
        else {
            $Lines = [System.Collections.Generic.List[string]]::new()
            $Lines.Add("| $($Properties -join ' | ') |")
            $Lines.Add("| $(($Properties | ForEach-Object { '---' }) -join ' | ') |")

            foreach ($Item in $ExportItems) {
                $Cells = foreach ($Property in $Properties) {
                    "$($Item.$Property)".Replace('|', '\|')
                }
                $Lines.Add("| $($Cells -join ' | ') |")
            }

            Set-Content -Path $Path -Value $Lines
        }

        Get-Item -Path $Path
    }
}
