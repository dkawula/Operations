---
description: Read-only modernization review of a PowerShell file against CLAUDE.md
---
Review the PowerShell file $ARGUMENTS against the rules in CLAUDE.md. Do NOT edit any file.

Output one Markdown table with columns: #, Finding, Line, Severity (High / Medium / Low), Suggested fix.
- High = a real bug, a secret, or something that can damage a system.
- Medium = will bite later (hardcoded values, silenced errors, deprecated modules or cmdlets, no -WhatIf on a state change, fixed sleeps).
- Low = style (aliases, unapproved verbs, smart quotes, Write-Host).

Look specifically for: variables used in functions but never passed in; functions defined twice; hardcoded passwords, IPs, paths, ISO files and names; retired modules (AzureAD, MSOnline, Microsoft.Graph.Intune, AzureRM); Get-WmiObject; Send-MailMessage; Nano Server; LBFO teaming for Hyper-V; native commands without a $LASTEXITCODE check.

Count repeated findings ("Write-Host x 92") instead of listing each one. End with the top 3 fixes in order.
