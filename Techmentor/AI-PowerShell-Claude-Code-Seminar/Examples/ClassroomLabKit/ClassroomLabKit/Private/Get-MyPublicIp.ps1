function Get-MyPublicIp {
    # Used to lock RDP to the instructor's own address. Wrapped so tests do not hit the internet.
    [CmdletBinding()]
    param()
    $ip = (Invoke-RestMethod -Uri 'https://api.ipify.org' -TimeoutSec 10).ToString().Trim()
    if (-not (Test-PublicIPv4 -IpAddress $ip)) { throw "Could not work out your public IPv4 address (got '$ip')." }
    $ip
}

function Test-PublicIPv4 {
    # A real internet address: IPv4, and not private, loopback, link-local, CGNAT or 0.0.0.0.
    param([string]$IpAddress)
    if ($IpAddress -notmatch '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$') { return $false }
    $o = 1..4 | ForEach-Object { [int]$Matches[$_] }
    if ($o | Where-Object { $_ -gt 255 }) { return $false }
    if ($o[0] -in 0, 10, 127 -or $o[0] -ge 224) { return $false }
    if ($o[0] -eq 172 -and $o[1] -ge 16 -and $o[1] -le 31) { return $false }
    if ($o[0] -eq 192 -and $o[1] -eq 168) { return $false }
    if ($o[0] -eq 169 -and $o[1] -eq 254) { return $false }
    if ($o[0] -eq 100 -and $o[1] -ge 64 -and $o[1] -le 127) { return $false }
    $true
}
