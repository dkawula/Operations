function Confirm-LabPath {
    <#
    .SYNOPSIS
    Makes sure a folder exists, creating it if needed, and returns it.
    .EXAMPLE
    Confirm-LabPath -Path D:\Lab\VHDs -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([System.IO.DirectoryInfo])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)][string]$Path
    )

    process {
        if (Test-Path -Path $Path -PathType Container) {
            return Get-Item -Path $Path
        }
        if ($PSCmdlet.ShouldProcess($Path, 'Create folder')) {
            New-Item -Path $Path -ItemType Directory -Force
        }
    }
}
