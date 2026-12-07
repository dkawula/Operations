function Invoke-ManagedDeviceAction {
    <#
    .SYNOPSIS
        Runs one remote action on one device: Sync, RemoteLock, Retire or Wipe.
    .DESCRIPTION
        The old script picked the action by commenting lines in and out (wipe was one '#' away).
        Here the action is a validated parameter, every action honours -WhatIf, and Retire/Wipe
        need the device name typed back before anything is sent.
    .EXAMPLE
        Invoke-ManagedDeviceAction -DeviceId $id -DeviceName LAPTOP-0042 -Action Sync
    .EXAMPLE
        Invoke-ManagedDeviceAction -DeviceId $id -DeviceName LAPTOP-0042 -Action Wipe -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Id')]
        [string]$DeviceId,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$DeviceName,

        [Parameter(Mandatory)]
        [ValidateSet('Sync', 'RemoteLock', 'Retire', 'Wipe')]
        [string]$Action,

        # Typed confirmation for Retire/Wipe. Leave empty to be prompted.
        [string]$ConfirmDeviceName
    )
    process {
        if (-not $PSCmdlet.ShouldProcess("$DeviceName ($DeviceId)", $Action)) { return }

        if ($Action -in 'Retire', 'Wipe') {
            if (-not $ConfirmDeviceName) {
                $ConfirmDeviceName = Read-Host -Prompt "$Action is destructive. Type the device name '$DeviceName' to continue"
            }
            if ($ConfirmDeviceName -cne $DeviceName) {
                throw "Typed name '$ConfirmDeviceName' does not match '$DeviceName'. $Action cancelled."
            }
        }

        switch ($Action) {
            'Sync'       { Sync-MgDeviceManagementManagedDevice -ManagedDeviceId $DeviceId -ErrorAction Stop }
            'RemoteLock' { Lock-MgDeviceManagementManagedDeviceRemote -ManagedDeviceId $DeviceId -ErrorAction Stop }
            'Retire'     { Invoke-MgRetireDeviceManagementManagedDevice -ManagedDeviceId $DeviceId -ErrorAction Stop }
            'Wipe'       { Clear-MgDeviceManagementManagedDevice -ManagedDeviceId $DeviceId -BodyParameter @{ keepEnrollmentData = $false; keepUserData = $false } -ErrorAction Stop }
        }
        [pscustomobject]@{ DeviceId = $DeviceId; DeviceName = $DeviceName; Action = $Action; SentAt = (Get-Date) }
    }
}
