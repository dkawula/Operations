function Get-DCHealth {
    <#
    .SYNOPSIS
        One result object per DC: reachable, each service state, and an overall Healthy flag.
    .EXAMPLE
        Get-DCHealth -ComputerName DC01, DC02 -Service NTDS, DNS, Netlogon
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$ComputerName,

        [Parameter(Mandatory)]
        [string[]]$Service
    )
    foreach ($dc in $ComputerName) {
        $row = [ordered]@{ ComputerName = $dc; Reachable = $false; Healthy = $false; Error = $null }
        foreach ($s in $Service) { $row[$s] = 'Unknown' }

        if (Test-DCReachable -ComputerName $dc) {
            $row.Reachable = $true
            try {
                $states = Get-DCServiceState -ComputerName $dc -Service $Service
                foreach ($st in $states) { $row[$st.Service] = $st.State }
                $row.Healthy = -not ($states | Where-Object { $_.State -ne 'Running' })
            }
            catch {
                $row.Error = $_.Exception.Message
                Write-Warning "Service check failed on ${dc}: $($row.Error)"
            }
        }
        else {
            $row.Error = 'Not reachable over WinRM'
        }
        [pscustomobject]$row
    }
}
