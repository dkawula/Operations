<#
.SYNOPSIS
    The non-AI baseline for Lab 5: a mechanical inventory of the Operations repo, built from the
    PowerShell syntax tree. Compare it with what Claude's subagents wrote: this finds patterns,
    Claude explains purpose and risk.
.EXAMPLE
    ./Build-Inventory.ps1 -RepoPath $HOME/Seminar/Operations -OutFile ./INVENTORY.md
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$RepoPath,
    [string[]]$Folder = @('Active Directory', 'Office365', 'MDE', 'WDS', 'Veeam'),
    [string]$OutFile = './INVENTORY.md'
)
$touch = [ordered]@{
    'AD'          = '(?i)\b(Get|Set|New|Remove)-AD\w+|DirectoryServices|repadmin|dcdiag'
    'Graph'       = '(?i)\b\w+-Mg\w+|graph\.microsoft\.com'
    'Intune'      = '(?i)Intune|managedDevice|deviceManagement'
    'Exchange'    = '(?i)Connect-ExchangeOnline|\b\w+-Mailbox\w*\b|ExchangeOnlineManagement'
    'Hyper-V'     = '(?i)\b(Get|New|Set|Start|Stop)-VM\w*\b'
    'Veeam'       = '(?i)\bVBR\w*|Veeam'
    'SMTP'        = '(?i)Send-MailMessage|Net\.Mail|SmtpClient'
    'Registry'    = '(?i)HKLM:|HKCU:|Registry::'
}
$retired = [ordered]@{
    'AzureAD'                 = '(?i)\b(Connect-AzureAD|Get-AzureAD\w*|Import-Module\s+AzureAD)\b'
    'MSOnline'                = '(?i)\b(Connect-MsolService|Get-Msol\w*)\b'
    'AzureRM'                 = '(?i)\b\w+-AzureRm\w*\b'
    'Microsoft.Graph.Intune'  = '(?i)Microsoft\.Graph\.Intune|Connect-MSGraph'
    'Get-WmiObject'           = '(?i)\b(Get-WmiObject|gwmi)\b'
    'Send-MailMessage'        = '(?i)\bSend-MailMessage\b'
    'Get-Service -ComputerName' = '(?i)Get-Service[^\r\n|]*-ComputerName'
    'Win32_Product'           = '(?i)Win32_Product'
}
$secret = '(?im)^\s*\$\w*(password|passwd|pwd|secret|apikey|token)\w*\s*=\s*["''][^"'']+["'']'
$rows = foreach ($f in $Folder) {
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $RepoPath $f) -Filter *.ps1 -File -ErrorAction SilentlyContinue) {
        $text = [IO.File]::ReadAllText($file.FullName)
        $lines = (($text -replace "\r?\n$", "") -split "`r?`n").Count
        $t = @($touch.Keys | Where-Object { $text -match $touch[$_] })
        $r = @($retired.Keys | Where-Object { $text -match $retired[$_] })
        $s = [regex]::Matches($text, $secret)
        $secretLines = @($s | ForEach-Object { ($text.Substring(0, $_.Index) -split "`n").Count })
        $risk = if ($secretLines.Count) { 'High' } elseif ($r.Count) { 'Medium' } else { 'Low' }
        $first = (($text -split "`r?`n") | Where-Object { $_ -match '^\s*#\s*\S' } | Select-Object -First 1)
        $purpose = if ($first) { ($first -replace '^\s*#+\s*', '').Trim() } else { '' }
        [pscustomobject]@{ Folder = $f; File = $file.Name; Lines = $lines; Purpose = $purpose
            Touches = ($t -join ', '); Retired = ($r -join ', ')
            Secrets = $(if ($secretLines.Count) { "yes, line $($secretLines -join ', ')" } else { 'no' }); Risk = $risk }
    }
}
$order = @{ High = 0; Medium = 1; Low = 2 }
$rows = $rows | Sort-Object @{ Expression = { $order[$_.Risk] } }, Folder, File
$md = New-Object System.Text.StringBuilder
[void]$md.AppendLine('# INVENTORY.md (mechanical baseline)').AppendLine()
[void]$md.AppendLine("Built by Build-Inventory.ps1 from the syntax of $(@($rows).Count) scripts in: $($Folder -join ', '). Purpose = the script's first comment line. Risk: High = a secret in the file, Medium = uses something retired, Low = neither. Claude's version (Lab 5) should explain purpose and risk better than this.").AppendLine()
[void]$md.AppendLine('| Risk | Folder | File | Lines | Purpose (first comment) | Touches | Retired things it uses | Secrets in code |').AppendLine('|---|---|---|---|---|---|---|---|')
foreach ($x in $rows) { [void]$md.AppendLine("| $($x.Risk) | $($x.Folder) | $($x.File) | $($x.Lines) | $($x.Purpose -replace '\|','/') | $($x.Touches) | $($x.Retired) | $($x.Secrets) |") }
[IO.File]::WriteAllText($OutFile, $md.ToString())
$rows
