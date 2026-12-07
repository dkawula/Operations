function Import-AzLabConfig {
    <#
    .SYNOPSIS
        Loads and validates the lab settings.
    .EXAMPLE
        $cfg = Import-AzLabConfig -Path .\config\AzLab.psd1
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$Path)
    $cfg = Import-PowerShellDataFile -Path $Path
    foreach ($k in 'ResourceGroup', 'Location', 'Owner', 'VnetName', 'VnetPrefix', 'SubnetName', 'SubnetPrefix', 'VmName', 'VmSize', 'Image', 'AdminUser', 'DenySubscriptions') {
        if (-not $cfg.ContainsKey($k) -or -not $cfg[$k]) { throw "Config '$Path' is missing '$k'." }
    }
    if ($cfg.ResourceGroup -notmatch '^rg-[a-z0-9-]+$') { throw "ResourceGroup '$($cfg.ResourceGroup)' must look like rg-something (lower case), so labs are easy to find and clean up." }
    if ($cfg.ResourceGroup -notmatch 'lab') { throw "ResourceGroup '$($cfg.ResourceGroup)' must contain 'lab', so nobody mistakes it for a real workload." }
    foreach ($p in $cfg.DenySubscriptions) {
        if ($cfg.ResourceGroup -like $p) { throw "ResourceGroup '$($cfg.ResourceGroup)' matches deny pattern '$p'." }
    }
    foreach ($k in 'VnetPrefix', 'SubnetPrefix') {
        if ($cfg[$k] -notmatch '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)[\d.]+/\d{1,2}$') { throw "$k '$($cfg[$k])' must be a private range (10.x, 172.16-31.x or 192.168.x) with a /prefix." }
    }
    $cfg
}
