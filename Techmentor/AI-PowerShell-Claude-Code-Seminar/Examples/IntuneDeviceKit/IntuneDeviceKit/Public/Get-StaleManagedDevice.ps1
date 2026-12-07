function Get-StaleManagedDevice {
    <#
    .SYNOPSIS
        Devices that have not checked in with Intune for N days. The server does the filtering.
    .EXAMPLE
        Get-StaleManagedDevice -Days 45 | Export-ManagedDeviceReport -Path .\stale.csv
    #>
    [CmdletBinding()]
    param(
        [ValidateRange(1, 3650)]
        [int]$Days = 30,

        [datetime]$Now = (Get-Date)
    )
    $cutoff = $Now.ToUniversalTime().AddDays(-$Days).ToString('yyyy-MM-ddTHH:mm:ssZ')
    $filter = "lastSyncDateTime le $cutoff"
    Write-Verbose "Graph filter: $filter"
    Get-MgDeviceManagementManagedDevice -All -Filter $filter -ErrorAction Stop |
        Select-Object -Property Id, DeviceName, UserPrincipalName, OperatingSystem, ComplianceState, LastSyncDateTime
}
