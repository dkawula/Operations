# ScriptReviewKit: the Lab 1 answer kit

The "after" for **Lab 1, build your first skill**. In Lab 1 you build this yourself, one step at a
time, with Claude Code. If you get stuck, or want to compare, this is a finished version.

A PowerShell script analyzer that:

| Step | Command | What it does |
|---|---|---|
| 1 Find | `Invoke-ScriptReview` | 12 built-in rules on the script's syntax tree, plus PSScriptAnalyzer when it is installed. Never runs the script. |
| 2 Report | `Export-ScriptReviewReport` | Markdown report: summary, every finding with its line, and how to fix each rule by hand with a before/after. |
| 3 Fix | `Repair-ScriptReviewFinding` | Fixes the safe ones (aliases, curly quotes, trailing spaces) into `<name>.fixed.ps1`. Never touches the original. Supports `-WhatIf`. Refuses to write a copy that doesn't parse. |
| 4 Compare | `Compare-ScriptVersion` | Original and fixed side by side: objects in the console, and an HTML page with changes highlighted. |
| 5 Audit | `Set-ScriptReviewAudit`, `Test-ScriptReviewAuditLog` | Every step appended to a JSON-lines log: who, which computer, when, the file's SHA-256, the result. Each record carries the hash of the one before, so an edited line is detected. Secret-looking keys are never written. Optional Windows event log. |

`.claude/skills/ps-review/SKILL.md` wraps it as a slash command: `/ps-review path\to\script.ps1`.

## Run it

```powershell
Import-Module ./ScriptReview/ScriptReview.psd1 -Force
Set-ScriptReviewAudit -LogPath ./logs
$f = Invoke-ScriptReview -Path ../../../Operations/'Active Directory'/Weekly-Health-Report.ps1   # or any script
$f | Format-Table Rule, Severity, Line, Message
$f | Export-ScriptReviewReport -OutFile ./reports/review.md
Repair-ScriptReviewFinding -Path <script> -WhatIf
Repair-ScriptReviewFinding -Path <script>
Compare-ScriptVersion <script> <script-name>.fixed.ps1 -ChangedOnly -OutFile ./reports/compare.html
Test-ScriptReviewAuditLog -Path (Get-ChildItem ./logs/*.jsonl).FullName
Invoke-Pester ./tests -Output Detailed      # 24 tests
```

On the practice script `Weekly-Health-Report.ps1` it finds 33 problems (1 Error: the SMTP password
on line 109), and 25 of them can be fixed automatically.

## The rules

SR001 aliases (auto) · SR002 plain-text secrets · SR003 Write-Host · SR004 empty catch ·
SR005 Invoke-Expression · SR006 function naming · SR007 `+=` in a loop · SR008 commands gone in
PowerShell 7 (Get-WmiObject, Get-Service -ComputerName, Send-MailMessage, SmtpClient) ·
SR009 trailing whitespace (auto) · SR010 no [CmdletBinding()] · SR011 curly quotes (auto) ·
SR012 hard-coded paths. `Get-ScriptReviewRule` lists them with the fix-by-hand guidance.

Runs on Windows PowerShell 5.1 and PowerShell 7 (Windows and Mac). Tested on PowerShell 7.4 with
Pester 5.6.1. Not tested here: Windows PowerShell 5.1, the event-log option, and PSScriptAnalyzer
merging (not installable in the test environment).
