function Test-DCReachable {
    <#
    .SYNOPSIS
        True when the DC answers WinRM (what the report needs), not just ping.
    .DESCRIPTION
        The original script only pinged. ICMP is often blocked, and a DC can ping while WinRM is down,
        so the service checks would fail later with a confusing error. Test-WSMan checks what we actually use.
    .EXAMPLE
        Test-DCReachable -ComputerName DC01
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$ComputerName
    )
    try {
        $null = Test-WSMan -ComputerName $ComputerName -ErrorAction Stop
        $true
    }
    catch {
        Write-Verbose "WinRM check failed for ${ComputerName}: $($_.Exception.Message)"
        $false
    }
}
