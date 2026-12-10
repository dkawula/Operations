---
name: ps-modernize
description: Read-only modernization review of one PowerShell script against CLAUDE.md. Use when asked what to modernize in a .ps1 file. Never edits files.
argument-hint: "[path-to-script]"
---

# Modernization review (read-only)

Review this file: $ARGUMENTS

Read CLAUDE.md first, then the file. Do not edit, create or run anything.

Output ONE table with these columns: #, Finding, Line, Severity (High/Medium/Low), Suggested fix.
High = breaks or leaks something. Medium = will bite you. Low = style.

Look for:
- variables used inside functions but never passed in
- duplicate function definitions
- hard-coded passwords, IP addresses, paths and names
- retired modules: AzureAD, MSOnline, AzureRM, Microsoft.Graph.Intune
- Get-WmiObject, Send-MailMessage, Get-Service -ComputerName, Win32_Product
- native commands (az, git, robocopy, dcdiag, repadmin) with no $LASTEXITCODE check

Count repeats ("Get-WmiObject, 6 places: lines 12, 40, ...") instead of one row each.

End with the top 3 fixes, in the order you'd do them.
