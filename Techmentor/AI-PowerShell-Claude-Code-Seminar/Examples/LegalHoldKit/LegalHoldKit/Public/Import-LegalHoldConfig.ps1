function Import-LegalHoldConfig {
    <#
    .SYNOPSIS
    Loads and checks the case config. Refuses to run with scopes that can change or delete mail.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })][string]$Path)
    $cfg = Import-PowerShellDataFile -Path $Path
    foreach ($k in 'Scopes', 'InternalDomains', 'HoldMethod', 'LogPath', 'CasePath') {
        if (-not $cfg.ContainsKey($k)) { throw "Config is missing '$k'." }
    }
    $tooBroad = @($cfg.Scopes | Where-Object { $_ -match '^(Mail\.ReadWrite|Mail\.Send|MailboxSettings\.ReadWrite|Directory\.ReadWrite\.All|User\.ReadWrite\.All)' })
    if ($tooBroad) { throw "REFUSED: scope(s) $($tooBroad -join ', ') can change or send mail. A legal-hold case never needs them." }
    if ($cfg.HoldMethod -notin 'Litigation', 'eDiscovery', 'Both') { throw "HoldMethod must be Litigation, eDiscovery or Both." }
    $cfg
}
