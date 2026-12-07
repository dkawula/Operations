function Import-LabConfig {
    <#
    .SYNOPSIS
    Loads and validates a lab configuration .psd1 file.
    .DESCRIPTION
    Replaces the hardcoded values that were spread through BigDemo_V7.ps1 (paths, domain,
    subnet, switch name, time zone). Throws if a required key is missing, so a typo fails
    at the start instead of 40 minutes into a build.
    .PARAMETER Path
    Path to the .psd1 file.
    .EXAMPLE
    $cfg = Import-LabConfig -Path .\config\LabConfig.psd1
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Test-Path -Path $_ -PathType Leaf })]
        [string]$Path
    )

    $config = Import-PowerShellDataFile -Path $Path

    $required = @(
        'Lab.WorkingDir'
        'Lab.Organization'
        'Lab.Owner'
        'Lab.TimeZone'
        'Domain.Name'
        'Network.SwitchName'
        'Network.Subnet'
    )
    foreach ($key in $required) {
        $section, $name = $key -split '\.', 2
        if (-not $config.ContainsKey($section) -or -not $config[$section].ContainsKey($name) -or
            [string]::IsNullOrWhiteSpace([string]$config[$section][$name])) {
            throw "LabConfig is missing required setting '$key' in $Path"
        }
    }

    if ($config.Lab.WorkingDir -match '\\$') {
        throw "Lab.WorkingDir must not end in a backslash: '$($config.Lab.WorkingDir)'"
    }

    $config
}
