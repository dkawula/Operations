function Invoke-AzLabGuestScript {
    <#
    .SYNOPSIS
        Runs a PowerShell script inside the lab VM through az vm run-command: no RDP, no WinRM, no open port.
    .DESCRIPTION
        The script is passed as @file, never inlined on the command line, so quotes, dollar signs and
        line breaks reach the guest intact. Runs as SYSTEM in the guest. Returns the guest's stdout/stderr.
    .EXAMPLE
        Invoke-AzLabGuestScript -ConfigPath .\config\AzLab.psd1 -ScriptPath .\guest\Configure-Guest.ps1
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string]$ConfigPath,
        [Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$ScriptPath
    )
    $cfg = Import-AzLabConfig -Path $ConfigPath
    $full = (Resolve-Path -Path $ScriptPath).Path
    if (-not $PSCmdlet.ShouldProcess($cfg.VmName, "Run $(Split-Path $full -Leaf) as SYSTEM")) { return }
    $r = Invoke-AzCli -Arguments @('vm', 'run-command', 'invoke', '--resource-group', $cfg.ResourceGroup, '--name', $cfg.VmName,
        '--command-id', 'RunPowerShellScript', '--scripts', "@$full")
    $std = $r.value | Where-Object { $_.code -like '*StdOut*' } | Select-Object -First 1
    $err = $r.value | Where-Object { $_.code -like '*StdErr*' } | Select-Object -First 1
    [pscustomobject]@{ VmName = $cfg.VmName; StdOut = $std.message; StdErr = $err.message; Succeeded = -not $err.message }
}
