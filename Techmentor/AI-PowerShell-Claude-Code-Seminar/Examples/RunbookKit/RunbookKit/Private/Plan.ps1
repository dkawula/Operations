function Get-PlanHash {
    # Hash of the plan content (without approval fields) so any edit after approval is detected.
    [CmdletBinding()]
    param([Parameter(Mandatory)][pscustomobject]$Plan)
    $core = [ordered]@{
        PlanId    = $Plan.PlanId
        Runbook   = $Plan.Runbook
        Handler   = $Plan.Handler
        CreatedBy = $Plan.CreatedBy
        CreatedAt = $Plan.CreatedAt
        Targets   = @($Plan.Targets | ForEach-Object { $_.Id })
    }
    $json = $core | ConvertTo-Json -Depth 5 -Compress
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($json)) | ForEach-Object { $_.ToString('x2') }) }
    finally { $sha.Dispose() }
}

function Get-RunbookTimestamp {
    # UTC time as 'yyyy-MM-dd HH:mm:ss.fffffffZ'. No 'T' on purpose: PowerShell 7's ConvertFrom-Json turns
    # ISO 8601 strings into [datetime], and writing them back drops trailing zeros, which changed the plan
    # hash about one run in ten. Found by a flaky Pester test.
    [CmdletBinding()]
    param([datetime]$Date = (Get-Date))
    $Date.ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss.fffffff', [Globalization.CultureInfo]::InvariantCulture) + 'Z'
}

function ConvertFrom-RunbookTimestamp {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Value)
    [datetime]::ParseExact($Value, "yyyy-MM-dd HH:mm:ss.fffffff'Z'", [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal)
}

function Get-CurrentOperator {
    # Who is running this. Wrapped so tests can pretend to be two different people.
    [CmdletBinding()]
    param()
    $name = if ($env:USERNAME) { $env:USERNAME } elseif ($env:USER) { $env:USER } else { [Environment]::UserName }
    if (-not $name) { throw 'Cannot tell who is running this, so the two-person rule cannot be checked.' }
    if ($env:USERDOMAIN) { "$env:USERDOMAIN\$name" } else { $name }
}

function Write-RunbookLog {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][hashtable]$Entry)
    $Entry.Time = Get-RunbookTimestamp
    # -WhatIf:$false on purpose: a dry run must still leave an audit trail.
    Add-Content -Path $Path -Value ($Entry | ConvertTo-Json -Compress -Depth 5) -Encoding UTF8 -WhatIf:$false
}
