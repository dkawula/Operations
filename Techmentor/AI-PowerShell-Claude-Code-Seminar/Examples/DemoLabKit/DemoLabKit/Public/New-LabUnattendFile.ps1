function New-LabUnattendFile {
    <#
    .SYNOPSIS
    Writes an unattend.xml for a lab VM.
    .DESCRIPTION
    Modernized New-UnattendFile from BigDemo_V7.ps1. The original read five script-level
    variables it never declared ($unattendSource, $Timezone, $adminPassword, $WindowsKey) and
    hardcoded RegisteredOrganization and RegisteredOwner, ignoring the -Organization and -Owner
    parameters of the main script. Everything is now a parameter, the password comes from a
    PSCredential and is encoded the way Setup expects (PlainText false).
    .PARAMETER Path
    Where to write the file. Existing files are replaced (supports -WhatIf).
    .PARAMETER AdminCredential
    Local administrator credential for the VM. Only the password is used.
    .PARAMETER ProductKey
    Optional. Leave out to use the edition's default (for example a KMS client key in your template).
    .EXAMPLE
    $cred = Get-Credential -UserName Administrator -Message 'Lab admin password'
    New-LabUnattendFile -Path .\out\unattend.xml -ComputerName DC1 -Organization 'Lab' -Owner 'Me' -TimeZone 'UTC' -AdminCredential $cred
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [ValidateLength(1, 15)][string]$ComputerName = '*',
        [Parameter(Mandatory)][string]$Organization,
        [Parameter(Mandatory)][string]$Owner,
        [Parameter(Mandatory)][string]$TimeZone,
        [Parameter(Mandatory)][pscredential]$AdminCredential,
        [ValidatePattern('^([A-Z0-9]{5}-){4}[A-Z0-9]{5}$')][string]$ProductKey
    )

    $templatePath = Join-Path -Path $PSScriptRoot -ChildPath '..\Private\unattend-template.xml'
    $unattend = [xml](Get-Content -Path $templatePath -Raw)

    $specialize = Get-UnattendChunk -Pass 'specialize' -Component 'Microsoft-Windows-Shell-Setup' -Unattend $unattend
    $specialize.ComputerName = $ComputerName
    $specialize.RegisteredOrganization = $Organization
    $specialize.RegisteredOwner = $Owner
    $specialize.TimeZone = $TimeZone

    if ($ProductKey) {
        $keyNode = $unattend.CreateElement('ProductKey', $unattend.DocumentElement.NamespaceURI)
        $keyNode.InnerText = $ProductKey
        [void]$specialize.AppendChild($keyNode)
    }

    $oobe = Get-UnattendChunk -Pass 'oobeSystem' -Component 'Microsoft-Windows-Shell-Setup' -Unattend $unattend
    $oobe.UserAccounts.AdministratorPassword.Value = ConvertTo-UnattendPassword -Password $AdminCredential.Password

    if ($PSCmdlet.ShouldProcess($Path, 'Write unattend file')) {
        $folder = Split-Path -Path $Path -Parent
        if ($folder) { [void](Confirm-LabPath -Path $folder) }
        $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
        $unattend.Save($fullPath)
        Get-Item -Path $fullPath
    }
}
