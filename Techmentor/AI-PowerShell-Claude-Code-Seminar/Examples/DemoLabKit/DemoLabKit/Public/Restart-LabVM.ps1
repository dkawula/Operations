function Restart-LabVM {
    <#
    .SYNOPSIS
    Restarts a lab VM. Refuses VMs that don't match the lab name prefix.
    .DESCRIPTION
    Modernized Restart-DemoVM. Adds -WhatIf, a name guard so it can't restart a VM outside
    the lab, and optionally waits for PowerShell Direct afterwards.
    .EXAMPLE
    Restart-LabVM -VMName LAB-DC1 -Prefix 'LAB-' -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory)][string]$VMName,
        [Parameter(Mandatory)][string]$Prefix,
        [pscredential]$WaitCredential
    )

    if (-not $VMName.StartsWith($Prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to restart '$VMName': it does not start with the lab prefix '$Prefix'."
    }

    if ($PSCmdlet.ShouldProcess($VMName, 'Restart VM')) {
        Write-LabLog -SystemName $VMName -Message 'Rebooting'
        Stop-VM -Name $VMName -Force -ErrorAction Stop
        Start-VM -Name $VMName -ErrorAction Stop
        if ($WaitCredential) {
            Wait-LabVMReady -VMName $VMName -Credential $WaitCredential
        }
    }
}
