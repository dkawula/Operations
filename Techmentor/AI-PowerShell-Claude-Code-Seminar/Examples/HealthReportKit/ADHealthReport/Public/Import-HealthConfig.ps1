function Import-HealthConfig {
    <#
    .SYNOPSIS
        Loads and validates the health report settings file.
    .EXAMPLE
        $cfg = Import-HealthConfig -Path .\config\HealthReport.psd1
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Test-Path -Path $_ -PathType Leaf })]
        [string]$Path
    )
    $cfg = Import-PowerShellDataFile -Path $Path
    foreach ($key in 'Services', 'Report', 'Mail') {
        if (-not $cfg.ContainsKey($key)) { throw "Config '$Path' is missing required setting '$key'." }
    }
    if (@($cfg.Services).Count -eq 0) { throw "Config '$Path': Services must list at least one service." }
    if ($cfg.Mail.Enabled -and -not $cfg.Mail.From) { throw "Config '$Path': Mail.From is required when Mail.Enabled is true." }
    $cfg
}
