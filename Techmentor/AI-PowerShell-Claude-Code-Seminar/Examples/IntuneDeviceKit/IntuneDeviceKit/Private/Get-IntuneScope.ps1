function Get-IntuneScope {
    # Least privilege: ask only for what the task needs.
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [ValidateSet('Read', 'Act')]
        [string]$Mode = 'Read'
    )
    $scopes = @('DeviceManagementManagedDevices.Read.All', 'User.Read.All')
    if ($Mode -eq 'Act') { $scopes += 'DeviceManagementManagedDevices.PrivilegedOperations.All' }
    $scopes
}
