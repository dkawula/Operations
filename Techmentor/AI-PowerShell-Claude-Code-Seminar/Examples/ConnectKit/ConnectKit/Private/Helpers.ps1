function Read-ConfirmName {
    # Wrapped so tests can mock it; Read-Host can't be mocked cleanly across hosts.
    [CmdletBinding()] param([string]$Prompt)
    Read-Host -Prompt $Prompt
}

function Write-ConnectionLog {
    <# Appends one JSON line per sign-in or API call. Never writes tokens. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Entry, [string]$LogPath = '~/.connectkit/logs')
    $dir = [System.IO.Path]::GetFullPath(($LogPath -replace '^~', $HOME))
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force -WhatIf:$false | Out-Null }
    $Entry['time'] = [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) + 'Z'
    $Entry['operator'] = [Environment]::UserName
    foreach ($k in @($Entry.Keys)) { if ($k -match 'token|secret|password') { $Entry.Remove($k) } }
    $file = Join-Path $dir ("connect-{0}.jsonl" -f [DateTime]::UtcNow.ToString('yyyyMMdd'))
    Add-Content -Path $file -Value ($Entry | ConvertTo-Json -Compress -Depth 4) -WhatIf:$false
}

function Get-AzAccessToken {
    <# Gets a token from the az profile in use. Returned only to the caller, never printed or logged. #>
    [CmdletBinding()] param([string]$Resource = 'https://management.azure.com')
    $t = Invoke-AzCli -Arguments @('account', 'get-access-token', '--resource', $Resource)
    $t.accessToken
}
