function Get-DCServiceState {
    <#
    .SYNOPSIS
        Reads the state of the listed services on one DC over CIM (WinRM).
    .DESCRIPTION
        Replaces 'Get-Service -ComputerName', which no longer exists in PowerShell 7.
        One CIM query per DC instead of one Get-Service call per service.
    .EXAMPLE
        Get-DCServiceState -ComputerName DC01 -Service NTDS, DNS
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ComputerName,

        [Parameter(Mandatory)]
        [string[]]$Service
    )
    $filter = ($Service | ForEach-Object { "Name='$_'" }) -join ' OR '
    $found = @(Get-CimInstance -ComputerName $ComputerName -ClassName Win32_Service -Filter $filter -ErrorAction Stop)
    foreach ($name in $Service) {
        $svc = $found | Where-Object { $_.Name -eq $name } | Select-Object -First 1
        $state = 'NotFound'
        if ($svc) { $state = [string]$svc.State }
        [pscustomobject]@{
            ComputerName = $ComputerName
            Service      = $name
            State        = $state
        }
    }
}
