function Write-LegalHoldLog {
    <# One JSON line per step, appended to the case log. Runs even under -WhatIf: a dry run leaves a trail too. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Entry, [Parameter(Mandatory)][string]$LogPath)
    $dir = [IO.Path]::GetFullPath(($LogPath -replace '^~', $HOME))
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force -WhatIf:$false | Out-Null }
    $Entry['time'] = [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) + 'Z'
    $Entry['operator'] = Get-LHOperator
    $Entry['computer'] = [Environment]::MachineName
    foreach ($k in @($Entry.Keys)) { if ($k -match 'token|secret|password') { $Entry.Remove($k) } }
    $file = Join-Path $dir ('legalhold-{0}.jsonl' -f [DateTime]::UtcNow.ToString('yyyyMMdd'))
    Add-Content -LiteralPath $file -Value ($Entry | ConvertTo-Json -Compress -Depth 6) -Encoding UTF8 -WhatIf:$false
}

function Get-LHOperator {
    <# Who is running this. Wrapped so tests can be two different people. #>
    [CmdletBinding()] param()
    $name = if ($env:USERNAME) { $env:USERNAME } elseif ($env:USER) { $env:USER } else { [Environment]::UserName }
    if (-not $name) { throw 'Cannot tell who is running this, so the two-person rule cannot be checked.' }
    if ($env:USERDOMAIN) { "$env:USERDOMAIN\$name" } else { $name }
}

function Test-LHRunByAgent {
    <# True when this is running inside an AI agent's shell. Claude Code sets CLAUDECODE=1. #>
    [CmdletBinding()] param()
    [bool]($env:CLAUDECODE -or $env:CLAUDE_CODE_ENTRYPOINT)
}

function Get-LHSha256 {
    [CmdletBinding()]
    param([string]$Text, [string]$Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = if ($Path) { [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Path).Path) } else { [Text.Encoding]::UTF8.GetBytes($Text) }
        -join ($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') })
    } finally { $sha.Dispose() }
}

function Get-LHPlanHash {
    <# Hash of what the plan will DO, without the approval fields, so any edit after approval is caught. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Plan)
    $core = [ordered]@{
        PlanId = $Plan.PlanId; CaseName = $Plan.CaseName; Mailbox = $Plan.Mailbox; Method = $Plan.Method
        Reason = $Plan.Reason; CreatedBy = $Plan.CreatedBy; CreatedAt = $Plan.CreatedAt
        Actions = @($Plan.Actions | ForEach-Object { "$($_.Type)|$($_.Target)" })
    }
    Get-LHSha256 -Text ($core | ConvertTo-Json -Depth 5 -Compress)
}

function Invoke-LHGraph {
    <# The only door to Graph in this kit, so tests can mock one function and logs see every call. #>
    [CmdletBinding()]
    param([ValidateSet('GET', 'POST')][string]$Method = 'GET', [Parameter(Mandatory)][string]$Uri, [hashtable]$Body)
    $p = @{ Method = $Method; Uri = $Uri; OutputType = 'PSObject' }
    if ($Body) { $p.Body = ($Body | ConvertTo-Json -Depth 6); $p.ContentType = 'application/json' }
    Invoke-MgGraphRequest @p
}

function Get-LHGraphAll {
    <# Follows @odata.nextLink so a long list is never cut off at the first page. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Uri, [int]$MaxPages = 20)
    $out = [System.Collections.Generic.List[object]]::new()
    $next = $Uri; $page = 0
    while ($next -and $page -lt $MaxPages) {
        $r = Invoke-LHGraph -Uri $next
        foreach ($v in @($r.value)) { if ($null -ne $v) { $out.Add($v) } }
        $next = $r.'@odata.nextLink'; $page++
    }
    , $out.ToArray()
}

function Test-LHExternalAddress {
    [CmdletBinding()]
    param([string]$Address, [string[]]$InternalDomains)
    if (-not $Address) { return $false }
    $domain = ($Address -replace '^smtp:', '' -split '@')[-1].ToLowerInvariant()
    -not ($InternalDomains | Where-Object { $domain -eq $_.ToLowerInvariant() -or $domain.EndsWith('.' + $_.ToLowerInvariant()) })
}

function New-LHFinding {
    [CmdletBinding()]
    param([string]$Category, [ValidateSet('High', 'Medium', 'Low', 'Info')][string]$Severity, [string]$Detail, $Evidence)
    [pscustomobject]@{ Category = $Category; Severity = $Severity; Detail = $Detail; Evidence = $Evidence }
}
