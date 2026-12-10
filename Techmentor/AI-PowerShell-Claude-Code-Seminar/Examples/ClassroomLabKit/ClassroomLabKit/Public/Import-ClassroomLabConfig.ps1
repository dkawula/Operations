function Import-ClassroomLabConfig {
    <#
    .SYNOPSIS
        Loads and checks the classroom settings: lab names, student IPs, sizes, images, deny list.
    .EXAMPLE
        $cfg = Import-ClassroomLabConfig -Path .\config\ClassroomLab.psd1
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$Path)
    $cfg = Import-PowerShellDataFile -Path $Path
    foreach ($k in 'Prefix', 'Location', 'Owner', 'Labs', 'DomainName', 'NetbiosName', 'AdminUser', 'DcSize', 'DcImage', 'JumpSize', 'JumpImage', 'JumpLicenseType', 'Repos', 'DenySubscriptions') {
        if (-not $cfg.ContainsKey($k) -or -not $cfg[$k]) { throw "Config '$Path' is missing '$k'." }
    }
    if ($cfg.Prefix -notmatch '^[a-z0-9]+$' -or $cfg.Prefix -notmatch 'lab') { throw "Prefix '$($cfg.Prefix)' must be lower-case letters/digits and contain 'lab' (groups are rg-<prefix>-labNN)." }
    $names = @($cfg.Labs | ForEach-Object { $_.Name })
    foreach ($l in $cfg.Labs) {
        if ($l.Name -notmatch '^lab\d{2}$') { throw "Lab name '$($l.Name)' must look like lab00..lab99." }
        if ($l.StudentIp -and -not (Test-PublicIPv4 -IpAddress $l.StudentIp)) { throw "StudentIp '$($l.StudentIp)' for $($l.Name) is not a public IPv4 address." }
    }
    if (($names | Select-Object -Unique).Count -ne $names.Count) { throw 'Two labs have the same name.' }
    if ($cfg.NetbiosName.Length -gt 15) { throw "NetbiosName '$($cfg.NetbiosName)' is longer than 15 characters." }
    foreach ($ip in @($cfg.InstructorIps)) { if ($ip -and -not (Test-PublicIPv4 -IpAddress $ip)) { throw "InstructorIps entry '$ip' is not a public IPv4 address." } }
    $cfg
}
