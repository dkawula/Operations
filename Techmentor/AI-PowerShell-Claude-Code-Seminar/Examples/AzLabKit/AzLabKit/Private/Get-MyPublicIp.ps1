function Get-MyPublicIp {
    # Used to lock RDP/WinRM to the caller's own address. Wrapped so tests do not hit the internet.
    [CmdletBinding()]
    param()
    $ip = (Invoke-RestMethod -Uri 'https://api.ipify.org' -TimeoutSec 10).ToString().Trim()
    if ($ip -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { throw "Could not work out your public IPv4 address (got '$ip')." }
    $ip
}
