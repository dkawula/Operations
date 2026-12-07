function Get-UserManagedDevice {
    <#
    .SYNOPSIS
        Lists a user's Intune managed devices, optionally filtered by device name.
    .DESCRIPTION
        Replaces Get-AADUser + Get-AADUserDevices + the hardcoded "Where Devicename -eq DKSURFACE02".
    .EXAMPLE
        Get-UserManagedDevice -UserPrincipalName alex@contoso.example
    .EXAMPLE
        Get-UserManagedDevice -UserPrincipalName alex@contoso.example -DeviceName LAPTOP-0042
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('UPN')]
        [string]$UserPrincipalName,

        [string]$DeviceName
    )
    process {
        $devices = @(Get-MgUserManagedDevice -UserId $UserPrincipalName -All -ErrorAction Stop)
        if ($DeviceName) { $devices = @($devices | Where-Object { $_.DeviceName -eq $DeviceName }) }
        foreach ($d in $devices) {
            [pscustomobject]@{
                Id                = $d.Id
                DeviceName        = $d.DeviceName
                User              = $UserPrincipalName
                OperatingSystem   = $d.OperatingSystem
                ComplianceState   = $d.ComplianceState
                LastSyncDateTime  = $d.LastSyncDateTime
                SerialNumber      = $d.SerialNumber
            }
        }
    }
}
