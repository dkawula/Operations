function Get-UnattendChunk {
    <#
    .SYNOPSIS
    Returns the <component> node for a given pass and component name in an unattend XML document.
    #>
    [CmdletBinding()]
    [OutputType([System.Xml.XmlElement])]
    param(
        [Parameter(Mandatory)][string]$Pass,
        [Parameter(Mandatory)][string]$Component,
        [Parameter(Mandatory)][xml]$Unattend
    )

    $Unattend.unattend.settings |
        Where-Object -Property pass -EQ -Value $Pass |
        Select-Object -ExpandProperty component |
        Where-Object -Property name -EQ -Value $Component
}
