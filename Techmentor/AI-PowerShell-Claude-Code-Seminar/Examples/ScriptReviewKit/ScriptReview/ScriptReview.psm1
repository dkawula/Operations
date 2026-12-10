#Requires -Version 5.1
<#
    ScriptReview: the Lab 1 answer kit.
    A PowerShell script analyzer you build with Claude Code, one step at a time:
      1. Invoke-ScriptReview          find the problems (AST rules + PSScriptAnalyzer when installed)
      2. Export-ScriptReviewReport    write a Markdown report with how to fix each one by hand
      3. Repair-ScriptReviewFinding   fix the safe ones automatically, into a COPY, never the original
      4. Compare-ScriptVersion        show original and fixed side by side (console + HTML)
      5. Set-ScriptReviewAudit /
         Write-ScriptReviewAudit /
         Test-ScriptReviewAuditLog    enterprise audit trail: JSON lines, hash-chained, secrets dropped
    Runs on Windows PowerShell 5.1 and PowerShell 7 (Windows or Mac). Reads scripts, never runs them.
#>

Set-StrictMode -Version 2.0

# ---------------------------------------------------------------- data
$script:AliasMap = @{
    '%' = 'ForEach-Object'; 'foreach' = 'ForEach-Object'; '?' = 'Where-Object'; 'where' = 'Where-Object'
    'select' = 'Select-Object'; 'sort' = 'Sort-Object'; 'group' = 'Group-Object'; 'measure' = 'Measure-Object'
    'ft' = 'Format-Table'; 'fl' = 'Format-List'; 'gci' = 'Get-ChildItem'; 'ls' = 'Get-ChildItem'; 'dir' = 'Get-ChildItem'
    'gc' = 'Get-Content'; 'cat' = 'Get-Content'; 'type' = 'Get-Content'; 'sc' = 'Set-Content'; 'echo' = 'Write-Output'
    'write' = 'Write-Output'; 'cd' = 'Set-Location'; 'sl' = 'Set-Location'; 'cls' = 'Clear-Host'; 'copy' = 'Copy-Item'
    'cp' = 'Copy-Item'; 'del' = 'Remove-Item'; 'rm' = 'Remove-Item'; 'erase' = 'Remove-Item'; 'rd' = 'Remove-Item'
    'mv' = 'Move-Item'; 'move' = 'Move-Item'; 'ren' = 'Rename-Item'; 'iex' = 'Invoke-Expression'; 'gwmi' = 'Get-WmiObject'
    'gsv' = 'Get-Service'; 'gps' = 'Get-Process'; 'ps' = 'Get-Process'; 'kill' = 'Stop-Process'; 'tee' = 'Tee-Object'
    'sleep' = 'Start-Sleep'; 'ni' = 'New-Item'; 'gi' = 'Get-Item'; 'gm' = 'Get-Member'; 'icm' = 'Invoke-Command'
    'irm' = 'Invoke-RestMethod'; 'iwr' = 'Invoke-WebRequest'; 'curl' = 'Invoke-WebRequest'; 'wget' = 'Invoke-WebRequest'
}

# One entry per rule: what it means, and how to fix it by hand. The report prints these.
$script:Rules = [ordered]@{
    SR001 = @{ Name = 'AliasInScript'; Severity = 'Warning'; AutoFix = $true
        Guidance = 'Spell the command out (gci -> Get-ChildItem, select -> Select-Object). Aliases differ between machines and PowerShell versions, and the next reader has to decode them.'
        Before = '$s = gci C:\Logs | ? { $_.Length -gt 1MB } | select Name'
        After  = '$s = Get-ChildItem C:\Logs | Where-Object { $_.Length -gt 1MB } | Select-Object Name' }
    SR002 = @{ Name = 'PlainTextSecret'; Severity = 'Error'; AutoFix = $false
        Guidance = 'Remove the secret from the file and rotate it: it is already in Git history. Read it at run time with Get-Credential, Microsoft.PowerShell.SecretManagement (Get-Secret) or Azure Key Vault, or switch to a method that needs no password (managed identity, certificate, Graph Send-MgUserMail).'
        Before = '$CredPassword = "P@ssw0rd!"'
        After  = '$cred = Get-Secret -Name SmtpRelay   # SecretManagement vault, nothing in the file' }
    SR003 = @{ Name = 'WriteHost'; Severity = 'Warning'; AutoFix = $false
        Guidance = 'Write-Host output cannot be captured, filtered or logged. Return objects with Write-Output, report progress with Write-Verbose or Write-Information, and log with your audit function. Not auto-fixed: it changes where the text goes.'
        Before = 'Write-Host "Checked $server"'
        After  = 'Write-Verbose "Checked $server"' }
    SR004 = @{ Name = 'EmptyCatch'; Severity = 'Warning'; AutoFix = $false
        Guidance = 'An empty catch hides failures. At minimum log the error ($_ and $_.ScriptStackTrace) and either rethrow with throw or return a clear failure result.'
        Before = 'try { Remove-Item $p } catch { }'
        After  = 'try { Remove-Item $p -ErrorAction Stop } catch { Write-Warning "Remove failed: $_"; throw }' }
    SR005 = @{ Name = 'InvokeExpression'; Severity = 'Error'; AutoFix = $false
        Guidance = 'Invoke-Expression runs any text as code, so anything that reaches the string can run. Call the command directly, use the call operator & with an argument array, or splat a hashtable.'
        Before = 'Invoke-Expression "robocopy $src $dst /MIR"'
        After  = '& robocopy.exe $src $dst /MIR' }
    SR006 = @{ Name = 'UnapprovedVerbOrName'; Severity = 'Information'; AutoFix = $false
        Guidance = 'Name functions Verb-Noun with an approved verb (Get-Verb lists them) so they are discoverable and import without warnings. Rename and update every caller in one change.'
        Before = 'function Getservicestatus($service, $server) { }'
        After  = 'function Get-ServiceStatus { [CmdletBinding()] param([string]$Name, [string]$ComputerName) }' }
    SR007 = @{ Name = 'ArrayAddInLoop'; Severity = 'Information'; AutoFix = $false
        Guidance = '$array += $item inside a loop copies the whole array every time. Assign the loop output instead ($r = foreach (...) { ... }) or use [System.Collections.Generic.List[object]].'
        Before = '$report = @(); foreach ($s in $servers) { $report += Get-Thing $s }'
        After  = '$report = foreach ($s in $servers) { Get-Thing $s }' }
    SR008 = @{ Name = 'LegacyCommand'; Severity = 'Warning'; AutoFix = $false
        Guidance = 'This command or parameter is gone or obsolete in PowerShell 7. Get-WmiObject -> Get-CimInstance. Get-Service -ComputerName -> Get-CimInstance Win32_Service -ComputerName, or Invoke-Command. Send-MailMessage and System.Net.Mail SMTP -> Microsoft Graph Send-MgUserMail.'
        Before = 'Get-WmiObject Win32_OperatingSystem -ComputerName $dc'
        After  = 'Get-CimInstance Win32_OperatingSystem -ComputerName $dc' }
    SR009 = @{ Name = 'TrailingWhitespace'; Severity = 'Information'; AutoFix = $true
        Guidance = 'Remove spaces and tabs at the end of lines. They make diffs noisy and hide real changes.'
        Before = '$x = 1   '
        After  = '$x = 1' }
    SR010 = @{ Name = 'NoCmdletBinding'; Severity = 'Information'; AutoFix = $false
        Guidance = 'Add [CmdletBinding()] and a param() block so the function gets -Verbose, -ErrorAction and (with SupportsShouldProcess) -WhatIf for free.'
        Before = 'function Get-Thing($Name) { }'
        After  = "function Get-Thing { [CmdletBinding()] param([Parameter(Mandatory)][string]`$Name) }" }
    SR011 = @{ Name = 'SmartQuotes'; Severity = 'Warning'; AutoFix = $true
        Guidance = 'Curly quotes pasted from Word, Outlook or a web page. PowerShell accepts some of them, other tools and Windows PowerShell 5.1 file encodings do not. Replace with straight quotes.'
        Before = "Write-Output $([char]0x201C)done$([char]0x201D)"
        After  = 'Write-Output "done"' }
    SR012 = @{ Name = 'HardcodedPath'; Severity = 'Information'; AutoFix = $false
        Guidance = 'Move drive-letter and UNC paths into a parameter or a config file (.psd1), with a sensible default. Use Join-Path or [IO.Path]::Combine so it also runs on a Mac.'
        Before = '$out = "D:\Reports\health.html"'
        After  = 'param([string]$OutFile = (Join-Path $PSScriptRoot "health.html"))' }
}

$script:SecretName = '(?i)(password|passwd|pwd|secret|apikey|api_key|token|clientsecret)'
$script:AuditLogPath = $null
$script:AuditRunId = $null
$script:AuditEventLog = $false

# ---------------------------------------------------------------- helpers
function New-Finding {
    param($Rule, $Path, $Line, $Column, $Text, $Message, [string]$Source = 'ScriptReview', $Severity)
    $r = $script:Rules[$Rule]
    if (-not $Severity) { $Severity = $r.Severity }
    [pscustomobject]@{
        PSTypeName = 'ScriptReview.Finding'
        Rule       = $Rule
        Name       = $r.Name
        Severity   = $Severity
        Line       = $Line
        Column     = $Column
        Text       = ("$Text").Trim()
        Message    = $Message
        Guidance   = $r.Guidance
        AutoFix    = [bool]$r.AutoFix
        Source     = $Source
        Path       = $Path
    }
}

function Get-ScriptAst {
    param([string]$Path)
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors)
    [pscustomobject]@{ Ast = $ast; Tokens = $tokens; Errors = $errors }
}

function Get-FileSha256 {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $stream = [System.IO.File]::OpenRead((Resolve-Path -LiteralPath $Path).ProviderPath)
        try { ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant() } finally { $stream.Dispose() }
    } finally { $sha.Dispose() }
}

function Get-StringSha256 {
    param([string]$Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Read-ScriptText {
    param([string]$Path)
    [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).ProviderPath)
}

# ---------------------------------------------------------------- 1. find
function Invoke-ScriptReview {
    <#
    .SYNOPSIS
        Reviews a PowerShell script and returns one finding per problem. Never runs the script.
    .EXAMPLE
        Invoke-ScriptReview -Path .\Weekly-Health-Report.ps1 | Format-Table Rule, Severity, Line, Message
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [string]$Path,
        # Also run PSScriptAnalyzer when it is installed (default: yes if available).
        [switch]$SkipPSScriptAnalyzer
    )
    process {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Script not found: $Path" }
        $full = (Resolve-Path -LiteralPath $Path).ProviderPath
        $parsed = Get-ScriptAst -Path $full
        $ast = $parsed.Ast
        $lines = (Read-ScriptText -Path $full) -split "`r?`n"
        $found = New-Object System.Collections.Generic.List[object]

        foreach ($e in @($parsed.Errors)) {
            if ($null -eq $e) { continue }
            $found.Add([pscustomobject]@{ PSTypeName = 'ScriptReview.Finding'; Rule = 'PARSE'; Name = 'ParseError'; Severity = 'Error'
                Line = $e.Extent.StartLineNumber; Column = $e.Extent.StartColumnNumber; Text = $e.Extent.Text; Message = $e.Message
                Guidance = 'The script does not parse. Fix this first: nothing else can be trusted until it does.'; AutoFix = $false; Source = 'Parser'; Path = $full })
        }

        # SR001 aliases, SR003 Write-Host, SR005 Invoke-Expression, SR008 legacy commands
        $commands = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)
        foreach ($c in $commands) {
            $name = $c.GetCommandName()
            if (-not $name) { continue }
            $l = $c.Extent.StartLineNumber; $col = $c.Extent.StartColumnNumber; $txt = $lines[$l - 1]
            $key = $name.ToLowerInvariant()
            if ($script:AliasMap.ContainsKey($key)) {
                $found.Add((New-Finding -Rule SR001 -Path $full -Line $l -Column $col -Text $txt -Message "Alias '$name' -> $($script:AliasMap[$key])"))
                $resolved = $script:AliasMap[$key]
            } else { $resolved = $name }
            switch -Regex ($resolved) {
                '^Write-Host$' { $found.Add((New-Finding -Rule SR003 -Path $full -Line $l -Column $col -Text $txt -Message 'Write-Host output cannot be captured or logged')) }
                '^Invoke-Expression$' { $found.Add((New-Finding -Rule SR005 -Path $full -Line $l -Column $col -Text $txt -Message 'Invoke-Expression runs text as code')) }
                '^(Get-WmiObject|Send-MailMessage)$' { $found.Add((New-Finding -Rule SR008 -Path $full -Line $l -Column $col -Text $txt -Message "$resolved is removed or obsolete in PowerShell 7")) }
                '^Get-Service$' {
                    $hasCn = @($c.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -match '^(?i)computer' }).Count -gt 0
                    if ($hasCn) { $found.Add((New-Finding -Rule SR008 -Path $full -Line $l -Column $col -Text $txt -Message 'Get-Service -ComputerName does not exist in PowerShell 7')) }
                }
                '^ConvertTo-SecureString$' {
                    $plain = @($c.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'AsPlainText' }).Count -gt 0
                    if ($plain) { $found.Add((New-Finding -Rule SR002 -Path $full -Line $l -Column $col -Text $txt -Message 'ConvertTo-SecureString -AsPlainText: the secret is in the script')) }
                }
            }
        }

        # SR008 System.Net.Mail SMTP client (password-based relay)
        $types = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'New-Object' }, $true)
        foreach ($t in $types) {
            if ($t.Extent.Text -match '(?i)(Net\.Mail\.SmtpClient)') {
                $l = $t.Extent.StartLineNumber
                $found.Add((New-Finding -Rule SR008 -Path $full -Line $l -Column $t.Extent.StartColumnNumber -Text $lines[$l - 1] -Message 'SmtpClient is obsolete; use Microsoft Graph Send-MgUserMail'))
            }
        }

        # SR002 plain-text secrets, SR007 += in loops
        $assigns = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)
        foreach ($a in $assigns) {
            $l = $a.Extent.StartLineNumber
            $left = $a.Left.Extent.Text
            $right = $a.Right.Extent.Text.Trim()
            if ($a.Operator -eq 'Equals' -and $left -match $script:SecretName -and $right -match '^["''].+["'']$') {
                $found.Add((New-Finding -Rule SR002 -Path $full -Line $l -Column $a.Extent.StartColumnNumber -Text $lines[$l - 1] -Message "Secret-looking value assigned to $left in plain text"))
            }
            if ($a.Operator -eq 'PlusEquals') {
                $p = $a.Parent; $inLoop = $false
                while ($p) {
                    if ($p -is [System.Management.Automation.Language.LoopStatementAst]) { $inLoop = $true; break }
                    if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { break }
                    $p = $p.Parent
                }
                if ($inLoop) { $found.Add((New-Finding -Rule SR007 -Path $full -Line $l -Column $a.Extent.StartColumnNumber -Text $lines[$l - 1] -Message "$left += inside a loop")) }
            }
        }

        # SR004 empty catch
        $catches = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CatchClauseAst] }, $true)
        foreach ($k in $catches) {
            if ($k.Body.Statements.Count -eq 0) {
                $l = $k.Extent.StartLineNumber
                $found.Add((New-Finding -Rule SR004 -Path $full -Line $l -Column $k.Extent.StartColumnNumber -Text $lines[$l - 1] -Message 'Empty catch block swallows errors'))
            }
        }

        # SR006 names, SR010 CmdletBinding
        $approved = @(Get-Verb | ForEach-Object { $_.Verb })
        $funcs = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
        foreach ($f in $funcs) {
            $l = $f.Extent.StartLineNumber
            $verb = if ($f.Name -match '^([A-Za-z]+)-[A-Za-z]') { $Matches[1] } else { $null }
            if (-not $verb -or $approved -notcontains $verb) {
                $found.Add((New-Finding -Rule SR006 -Path $full -Line $l -Column $f.Extent.StartColumnNumber -Text $lines[$l - 1] -Message "Function '$($f.Name)' is not Verb-Noun with an approved verb"))
            }
            $hasBinding = $false
            if ($f.Body.ParamBlock) {
                $hasBinding = @($f.Body.ParamBlock.Attributes | Where-Object { $_.TypeName.Name -eq 'CmdletBinding' }).Count -gt 0
            }
            if (-not $hasBinding) {
                $found.Add((New-Finding -Rule SR010 -Path $full -Line $l -Column $f.Extent.StartColumnNumber -Text $lines[$l - 1] -Message "Function '$($f.Name)' has no [CmdletBinding()] param() block"))
            }
        }

        # SR012 hard-coded drive-letter / UNC paths in string constants
        $strings = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst] }, $true)
        foreach ($s in $strings) {
            $v = $s.Value
            if ($v -match '^[A-Za-z]:\\[^\\]' -or $v -match '^\\\\[A-Za-z0-9]') {
                $l = $s.Extent.StartLineNumber
                $found.Add((New-Finding -Rule SR012 -Path $full -Line $l -Column $s.Extent.StartColumnNumber -Text $lines[$l - 1] -Message "Hard-coded path '$v'"))
            }
        }

        # SR009 trailing whitespace, SR011 smart quotes (text rules)
        $smart = "[$([char]0x2018)$([char]0x2019)$([char]0x201C)$([char]0x201D)]"
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '[ \t]+$') { $found.Add((New-Finding -Rule SR009 -Path $full -Line ($i + 1) -Column ($lines[$i].TrimEnd().Length + 1) -Text $lines[$i] -Message 'Trailing whitespace')) }
            if ($lines[$i] -match $smart) { $found.Add((New-Finding -Rule SR011 -Path $full -Line ($i + 1) -Column 1 -Text $lines[$i] -Message 'Curly (smart) quotes in code')) }
        }

        # PSScriptAnalyzer, when installed: Microsoft's own rules on top of ours
        if (-not $SkipPSScriptAnalyzer -and (Get-Module -ListAvailable -Name PSScriptAnalyzer)) {
            Import-Module PSScriptAnalyzer -ErrorAction SilentlyContinue
            foreach ($d in @(Invoke-ScriptAnalyzer -Path $full -ErrorAction SilentlyContinue)) {
                $found.Add([pscustomobject]@{ PSTypeName = 'ScriptReview.Finding'; Rule = $d.RuleName; Name = $d.RuleName; Severity = "$($d.Severity)"
                    Line = $d.Line; Column = $d.Column; Text = "$($d.Extent.Text)".Trim(); Message = $d.Message
                    Guidance = 'See the PSScriptAnalyzer rule documentation for this rule (learn.microsoft.com/powershell/utility-modules/psscriptanalyzer/rules/readme).'
                    AutoFix = $false; Source = 'PSScriptAnalyzer'; Path = $full })
            }
        }

        $order = @{ Error = 0; Warning = 1; Information = 2 }
        $result = $found | Sort-Object @{ Expression = { if ($order.ContainsKey($_.Severity)) { $order[$_.Severity] } else { 3 } } }, Line, Rule
        Write-ScriptReviewAudit -Action 'Review' -Target $full -Result 'Success' -Data @{ findings = @($result).Count; errors = @($result | Where-Object Severity -eq 'Error').Count }
        $result
    }
}

# ---------------------------------------------------------------- 2. report
function Export-ScriptReviewReport {
    <#
    .SYNOPSIS
        Writes a Markdown report: summary, every finding with its line, and how to fix each rule by hand.
    .EXAMPLE
        Invoke-ScriptReview .\old.ps1 | Export-ScriptReviewReport -OutFile .\reports\old.review.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipeline)] [object[]]$Finding,
        [Parameter(Mandatory)] [string]$OutFile,
        [string]$Title
    )
    begin { $all = New-Object System.Collections.Generic.List[object] }
    process { foreach ($f in $Finding) { $all.Add($f) } }
    end {
        $script = if ($all.Count) { $all[0].Path } else { '(no findings)' }
        if (-not $Title) { $Title = "Script review: $(Split-Path -Leaf $script)" }
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.AppendLine("# $Title").AppendLine()
        [void]$sb.AppendLine("Reviewed: ``$script``  ").AppendLine("When: $((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm')) UTC  ")
        if ($script -ne '(no findings)') { [void]$sb.AppendLine("SHA-256: ``$(Get-FileSha256 $script)``") }
        [void]$sb.AppendLine()
        [void]$sb.AppendLine('## Summary').AppendLine()
        [void]$sb.AppendLine('| Severity | Count |').AppendLine('|---|---|')
        foreach ($s in 'Error', 'Warning', 'Information') { [void]$sb.AppendLine("| $s | $(@($all | Where-Object Severity -eq $s).Count) |") }
        $fixable = @($all | Where-Object AutoFix).Count
        [void]$sb.AppendLine().AppendLine("**$($all.Count) findings. $fixable can be fixed automatically** (Repair-ScriptReviewFinding writes a copy; the original is never changed).").AppendLine()
        [void]$sb.AppendLine('## Findings').AppendLine()
        [void]$sb.AppendLine('| # | Severity | Rule | Line | Problem | Auto-fix |').AppendLine('|---|---|---|---|---|---|')
        $n = 0
        foreach ($f in $all) {
            $n++
            $msg = ("$($f.Message)" -replace '\|', '\|')
            [void]$sb.AppendLine("| $n | $($f.Severity) | $($f.Rule) $($f.Name) | $($f.Line) | $msg | $(if ($f.AutoFix) { 'yes' } else { 'by hand' }) |")
        }
        [void]$sb.AppendLine().AppendLine('## How to fix each one by hand').AppendLine()
        foreach ($g in ($all | Group-Object Rule)) {
            $first = $g.Group[0]
            [void]$sb.AppendLine("### $($g.Name) $($first.Name) ($($g.Count), lines $((($g.Group | ForEach-Object { $_.Line }) | Select-Object -Unique) -join ', '))").AppendLine()
            [void]$sb.AppendLine($first.Guidance).AppendLine()
            if ($script:Rules.Contains($g.Name)) {
                $r = $script:Rules[$g.Name]
                [void]$sb.AppendLine('```powershell').AppendLine("# Before").AppendLine($r.Before).AppendLine("# After").AppendLine($r.After).AppendLine('```').AppendLine()
            }
        }
        if ($PSCmdlet.ShouldProcess($OutFile, 'Write review report')) {
            $dir = Split-Path -Parent $OutFile
            if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            [System.IO.File]::WriteAllText($OutFile, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
            Write-ScriptReviewAudit -Action 'Report' -Target $script -Result 'Success' -Data @{ report = $OutFile; findings = $all.Count }
            Get-Item -LiteralPath $OutFile
        }
    }
}

# ---------------------------------------------------------------- 3. fix (into a copy)
function Repair-ScriptReviewFinding {
    <#
    .SYNOPSIS
        Applies the safe, mechanical fixes (aliases, smart quotes, trailing whitespace) to a COPY of the script.
        The original is never touched. The copy must parse, or nothing is written.
    .EXAMPLE
        Repair-ScriptReviewFinding -Path .\old.ps1 -WhatIf
        Repair-ScriptReviewFinding -Path .\old.ps1            # writes .\old.fixed.ps1
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string]$Path,
        [string]$OutFile,
        [ValidateSet('SR001', 'SR009', 'SR011')] [string[]]$Rule = @('SR001', 'SR009', 'SR011')
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Script not found: $Path" }
    $full = (Resolve-Path -LiteralPath $Path).ProviderPath
    if (-not $OutFile) { $OutFile = [IO.Path]::Combine((Split-Path -Parent $full), ([IO.Path]::GetFileNameWithoutExtension($full) + '.fixed.ps1')) }
    $outFull = [IO.Path]::GetFullPath($OutFile)
    if ($outFull -eq $full) { throw 'OutFile must be a different file: the original is never overwritten.' }

    $text = Read-ScriptText -Path $full
    $applied = New-Object System.Collections.Generic.List[object]

    if ($Rule -contains 'SR001') {
        $parsed = Get-ScriptAst -Path $full
        $edits = foreach ($c in $parsed.Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
            $first = $c.CommandElements[0]
            if ($first -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) { continue }
            if ($first.StringConstantType -ne 'BareWord') { continue }
            $key = $first.Value.ToLowerInvariant()
            if ($script:AliasMap.ContainsKey($key)) {
                [pscustomobject]@{ Start = $first.Extent.StartOffset; End = $first.Extent.EndOffset; Old = $first.Value; New = $script:AliasMap[$key]; Line = $first.Extent.StartLineNumber }
            }
        }
        foreach ($e in @($edits | Sort-Object Start -Descending)) {
            $text = $text.Substring(0, $e.Start) + $e.New + $text.Substring($e.End)
            $applied.Add([pscustomobject]@{ Rule = 'SR001'; Line = $e.Line; Change = "$($e.Old) -> $($e.New)" })
        }
    }
    if ($Rule -contains 'SR011') {
        $map = @{ ([char]0x2018) = "'"; ([char]0x2019) = "'"; ([char]0x201C) = '"'; ([char]0x201D) = '"' }
        $lines = $text -split "`n"
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $before = $lines[$i]
            foreach ($k in $map.Keys) { $lines[$i] = $lines[$i].Replace([string]$k, $map[$k]) }
            if ($lines[$i] -ne $before) { $applied.Add([pscustomobject]@{ Rule = 'SR011'; Line = $i + 1; Change = 'curly quotes -> straight quotes' }) }
        }
        $text = $lines -join "`n"
    }
    if ($Rule -contains 'SR009') {
        $lines = $text -split "`n"
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $cr = $lines[$i].EndsWith("`r")
            $body = $lines[$i].TrimEnd("`r")
            $trim = $body.TrimEnd(' ', "`t")
            if ($trim -ne $body) { $applied.Add([pscustomobject]@{ Rule = 'SR009'; Line = $i + 1; Change = 'trailing whitespace removed' }) }
            $lines[$i] = $trim + $(if ($cr) { "`r" } else { '' })
        }
        $text = $lines -join "`n"
    }

    # Safety: the fixed copy must parse before it is written.
    $tokens = $null; $errs = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$errs)
    if ($errs -and @($errs).Count) { throw "Fixed copy would not parse: $($errs[0].Message). Nothing written." }

    $result = [pscustomobject]@{
        PSTypeName   = 'ScriptReview.RepairResult'
        OriginalPath = $full
        FixedPath    = $outFull
        FixCount     = $applied.Count
        Fixes        = $applied.ToArray()
        OriginalHash = Get-FileSha256 $full
        FixedHash    = Get-StringSha256 $text
        Written      = $false
    }
    if ($PSCmdlet.ShouldProcess($outFull, "Write fixed copy with $($applied.Count) fixes")) {
        $bom = [System.IO.File]::ReadAllBytes($full)
        $hasBom = $bom.Length -ge 3 -and $bom[0] -eq 0xEF -and $bom[1] -eq 0xBB -and $bom[2] -eq 0xBF
        [System.IO.File]::WriteAllText($outFull, $text, (New-Object System.Text.UTF8Encoding($hasBom)))
        $result.Written = $true
        $result.FixedHash = Get-FileSha256 $outFull
    }
    Write-ScriptReviewAudit -Action 'Repair' -Target $full -Result $(if ($result.Written) { 'Success' } else { 'WhatIf' }) -Data @{ fixedPath = $outFull; fixes = $applied.Count; originalSha256 = $result.OriginalHash; fixedSha256 = $result.FixedHash }
    $result
}

# ---------------------------------------------------------------- 4. compare side by side
function Compare-ScriptVersion {
    <#
    .SYNOPSIS
        Compares two versions of a script line by line. Returns side-by-side rows; -OutFile also writes an HTML page.
    .EXAMPLE
        Compare-ScriptVersion .\old.ps1 .\old.fixed.ps1 -ChangedOnly | Format-Table -AutoSize
        Compare-ScriptVersion .\old.ps1 .\old.fixed.ps1 -OutFile .\reports\old.compare.html
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0)] [string]$ReferencePath,
        [Parameter(Mandatory, Position = 1)] [string]$DifferencePath,
        [string]$OutFile,
        [switch]$ChangedOnly
    )
    # Split into lines; a final newline does not make an extra empty line.
    $a = @((Read-ScriptText $ReferencePath) -replace '\r?\n$', '' -split "`r?`n")
    $b = @((Read-ScriptText $DifferencePath) -replace '\r?\n$', '' -split "`r?`n")
    $n = $a.Count; $m = $b.Count
    # Longest common subsequence table (fine for scripts up to a few thousand lines).
    $lcs = New-Object 'int[,]' ($n + 1), ($m + 1)
    for ($i = $n - 1; $i -ge 0; $i--) {
        for ($j = $m - 1; $j -ge 0; $j--) {
            if ($a[$i] -ceq $b[$j]) { $lcs[$i, $j] = $lcs[($i + 1), ($j + 1)] + 1 }
            else { $lcs[$i, $j] = [Math]::Max($lcs[($i + 1), $j], $lcs[$i, ($j + 1)]) }
        }
    }
    $rows = New-Object System.Collections.Generic.List[object]
    $i = 0; $j = 0; $pendL = New-Object System.Collections.Generic.List[object]; $pendR = New-Object System.Collections.Generic.List[object]
    $flush = {
        $k = [Math]::Max($pendL.Count, $pendR.Count)
        for ($x = 0; $x -lt $k; $x++) {
            $l = if ($x -lt $pendL.Count) { $pendL[$x] } else { $null }
            $r = if ($x -lt $pendR.Count) { $pendR[$x] } else { $null }
            $change = if ($l -and $r) { 'Changed' } elseif ($l) { 'Removed' } else { 'Added' }
            $rows.Add([pscustomobject]@{ PSTypeName = 'ScriptReview.CompareRow'; Change = $change
                    LeftLine = $(if ($l) { $l.N }); Left = $(if ($l) { $l.T }); RightLine = $(if ($r) { $r.N }); Right = $(if ($r) { $r.T }) })
        }
        $pendL.Clear(); $pendR.Clear()
    }
    while ($i -lt $n -or $j -lt $m) {
        if ($i -lt $n -and $j -lt $m -and $a[$i] -ceq $b[$j]) {
            & $flush
            $rows.Add([pscustomobject]@{ PSTypeName = 'ScriptReview.CompareRow'; Change = 'Same'; LeftLine = $i + 1; Left = $a[$i]; RightLine = $j + 1; Right = $b[$j] })
            $i++; $j++
        } elseif ($j -lt $m -and ($i -ge $n -or $lcs[$i, ($j + 1)] -ge $lcs[($i + 1), $j])) {
            $pendR.Add([pscustomobject]@{ N = $j + 1; T = $b[$j] }); $j++
        } else {
            $pendL.Add([pscustomobject]@{ N = $i + 1; T = $a[$i] }); $i++
        }
    }
    & $flush

    if ($OutFile -and $PSCmdlet.ShouldProcess($OutFile, 'Write side-by-side HTML')) {
        $enc = { param($s) if ($null -eq $s) { '' } else { [System.Net.WebUtility]::HtmlEncode($s) } }
        $color = @{ Same = ''; Changed = ' class="chg"'; Added = ' class="add"'; Removed = ' class="del"' }
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.Append('<!DOCTYPE html><html><head><meta charset="utf-8"><title>Compare</title><style>')
        [void]$sb.Append('body{font-family:Segoe UI,Arial,sans-serif;margin:16px}table{border-collapse:collapse;width:100%;table-layout:fixed}')
        [void]$sb.Append('td{font-family:Consolas,Menlo,monospace;font-size:13px;white-space:pre-wrap;vertical-align:top;padding:1px 6px;border-bottom:1px solid #eee}')
        [void]$sb.Append('td.n{width:3.5em;color:#888;text-align:right}th{text-align:left;background:#1e293b;color:#fff;padding:6px}')
        [void]$sb.Append('tr.chg td.t{background:#fef3c7}tr.add td.r{background:#dcfce7}tr.del td.l{background:#fee2e2}</style></head><body>')
        $changed = @($rows | Where-Object Change -ne 'Same').Count
        [void]$sb.Append("<h2>Side by side</h2><p>$changed changed lines. Yellow = changed, green = added, red = removed.</p>")
        [void]$sb.Append("<table><tr><th colspan=2>$(& $enc $ReferencePath)</th><th colspan=2>$(& $enc $DifferencePath)</th></tr>")
        foreach ($r in $rows) {
            if ($ChangedOnly -and $r.Change -eq 'Same') { continue }
            [void]$sb.Append("<tr$($color[$r.Change])><td class=n>$($r.LeftLine)</td><td class=""t l"">$(& $enc $r.Left)</td><td class=n>$($r.RightLine)</td><td class=""t r"">$(& $enc $r.Right)</td></tr>")
        }
        [void]$sb.Append('</table></body></html>')
        $dir = Split-Path -Parent $OutFile
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        [System.IO.File]::WriteAllText($OutFile, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
        Write-ScriptReviewAudit -Action 'Compare' -Target $ReferencePath -Result 'Success' -Data @{ difference = $DifferencePath; html = $OutFile; changedRows = $changed }
    }
    if ($ChangedOnly) { $rows | Where-Object Change -ne 'Same' } else { $rows }
}

# ---------------------------------------------------------------- 5. enterprise audit log
function Set-ScriptReviewAudit {
    <#
    .SYNOPSIS
        Turns on the audit trail: every review, report, repair and compare is appended to a JSON-lines log.
    .EXAMPLE
        Set-ScriptReviewAudit -LogPath .\logs
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ParameterSetName = 'On')] [string]$LogPath,
        # Also write to the Windows Application event log (source must already exist; create it once as admin).
        [Parameter(ParameterSetName = 'On')] [switch]$EventLog,
        [Parameter(Mandatory, ParameterSetName = 'Off')] [switch]$Disable
    )
    if ($Disable) { $script:AuditLogPath = $null; $script:AuditEventLog = $false; return }
    if (-not (Test-Path -LiteralPath $LogPath)) { New-Item -ItemType Directory -Path $LogPath -Force | Out-Null }
    $script:AuditLogPath = Join-Path (Resolve-Path -LiteralPath $LogPath).ProviderPath ("scriptreview-{0}.jsonl" -f (Get-Date -Format 'yyyyMMdd'))
    $script:AuditRunId = [guid]::NewGuid().ToString()
    $script:AuditEventLog = [bool]$EventLog
    Write-ScriptReviewAudit -Action 'AuditStart' -Target $script:AuditLogPath -Result 'Success'
    $script:AuditLogPath
}

function Write-ScriptReviewAudit {
    <#
    .SYNOPSIS
        Appends one audit record. Each record carries the SHA-256 of the previous one, so an edited or deleted
        line breaks the chain (Test-ScriptReviewAuditLog finds it). Secret-looking keys are never written.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Action,
        [string]$Target,
        [ValidateSet('Success', 'Failure', 'WhatIf', 'Info')] [string]$Result = 'Info',
        [hashtable]$Data = @{}
    )
    if (-not $script:AuditLogPath) { return }
    $clean = [ordered]@{}
    foreach ($k in ($Data.Keys | Sort-Object)) { if ($k -notmatch $script:SecretName) { $clean[$k] = $Data[$k] } }
    $prev = '0' * 64
    if (Test-Path -LiteralPath $script:AuditLogPath) {
        $last = Get-Content -LiteralPath $script:AuditLogPath -Tail 1 -ErrorAction SilentlyContinue
        if ($last) { $prev = ($last | ConvertFrom-Json).hash }
    }
    $user = if ($env:USERNAME) { $env:USERNAME } elseif ($env:USER) { $env:USER } else { [Environment]::UserName }
    $rec = [ordered]@{
        time     = (Get-Date).ToUniversalTime().ToString('o')
        runId    = $script:AuditRunId
        operator = $user
        computer = [Environment]::MachineName
        action   = $Action
        target   = $Target
        sha256   = Get-FileSha256 $Target
        result   = $Result
        data     = $clean
        prevHash = $prev
    }
    $body = $rec | ConvertTo-Json -Compress -Depth 5
    $rec['hash'] = Get-StringSha256 ($prev + $body)
    $line = $rec | ConvertTo-Json -Compress -Depth 5
    [System.IO.File]::AppendAllText($script:AuditLogPath, $line + [Environment]::NewLine, (New-Object System.Text.UTF8Encoding($false)))
    if ($script:AuditEventLog -and [Environment]::OSVersion.Platform -eq 'Win32NT') {
        try {
            if ([System.Diagnostics.EventLog]::SourceExists('ScriptReview')) {
                [System.Diagnostics.EventLog]::WriteEntry('ScriptReview', $line, 'Information', 1000)
            }
        } catch { Write-Verbose "Event log write skipped: $_" }
    }
}

function Test-ScriptReviewAuditLog {
    <#
    .SYNOPSIS
        Re-computes the hash chain of an audit log. Returns Valid = $false and the first broken line if anything was edited or removed.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)] [string]$Path)
    $prev = '0' * 64; $n = 0
    foreach ($line in [System.IO.File]::ReadAllLines((Resolve-Path -LiteralPath $Path).ProviderPath)) {
        if (-not $line.Trim()) { continue }
        $n++
        $o = $line | ConvertFrom-Json
        # Hash the line exactly as it was written, minus its own hash. Re-serialising the parsed object would NOT
        # round-trip (PowerShell 7 turns the time text into a DateTime and drops trailing zeros), giving false alarms.
        $body = $line.TrimEnd() -replace ',"hash":"[0-9a-f]{64}"\}$', '}'
        $expected = Get-StringSha256 ($prev + $body)
        if ($o.prevHash -ne $prev -or $o.hash -ne $expected) {
            return [pscustomobject]@{ Valid = $false; Records = $n; BrokenAt = $n; Path = $Path }
        }
        $prev = $o.hash
    }
    [pscustomobject]@{ Valid = $true; Records = $n; BrokenAt = $null; Path = $Path }
}

function Get-ScriptReviewRule {
    <# .SYNOPSIS Lists the rules, their severity, whether they auto-fix, and the fix-by-hand guidance. #>
    [CmdletBinding()] param()
    foreach ($k in $script:Rules.Keys) {
        $r = $script:Rules[$k]
        [pscustomobject]@{ Rule = $k; Name = $r.Name; Severity = $r.Severity; AutoFix = $r.AutoFix; Guidance = $r.Guidance }
    }
}

Export-ModuleMember -Function Invoke-ScriptReview, Export-ScriptReviewReport, Repair-ScriptReviewFinding, Compare-ScriptVersion,
    Set-ScriptReviewAudit, Write-ScriptReviewAudit, Test-ScriptReviewAuditLog, Get-ScriptReviewRule
