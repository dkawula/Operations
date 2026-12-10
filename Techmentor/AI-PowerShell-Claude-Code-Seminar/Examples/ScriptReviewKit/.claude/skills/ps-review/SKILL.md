---
name: ps-review
description: Review a PowerShell script for problems, write a report with fix-by-hand guidance, optionally auto-fix the safe ones into a copy, show original and fixed side by side, and audit-log every step. Use when asked to review, analyze, lint or check a .ps1/.psm1 file.
argument-hint: "[path-to-script]"
---

# Review a PowerShell script, step by step

Script to review: $ARGUMENTS

We are experienced PowerShell engineers. Work in lock-step: do ONE step, show what you
ran and what came back, explain it in plain words, then stop and wait for me to say
"next". Never change the original script.

1. **Load the analyzer and turn on the audit log.**
   ```powershell
   Import-Module ${CLAUDE_SKILL_DIR}/../../../ScriptReview/ScriptReview.psd1 -Force
   Set-ScriptReviewAudit -LogPath ./logs
   ```
2. **Find the problems.** Run `Invoke-ScriptReview -Path <script>` and show a table of
   Rule, Severity, Line and Message, Errors first. Say how many can be auto-fixed.
3. **Write the report.** Pipe the findings to
   `Export-ScriptReviewReport -OutFile ./reports/<name>.review.md`. Summarize the top three
   problems and, for each, how to fix it by hand with a before/after snippet.
4. **Offer the automatic fix.** First run `Repair-ScriptReviewFinding -Path <script> -WhatIf`
   and tell me what it would change. Only after I say yes, run it without -WhatIf. It
   writes `<name>.fixed.ps1`; the original stays as it was.
5. **Compare side by side.** Run `Compare-ScriptVersion <script> <name>.fixed.ps1 -ChangedOnly`
   and also write `-OutFile ./reports/<name>.compare.html`. Tell me to open the HTML, or
   `code --diff <script> <name>.fixed.ps1` in VS Code.
6. **Prove the audit trail.** Run `Test-ScriptReviewAuditLog` on the log in `./logs` and show
   the last three records (action, result, sha256).
7. **What's left for a human.** List the by-hand findings (secrets, Write-Host, legacy
   commands, naming) as a checklist. Do not fix them unless I ask.

## Rules

- Read and analyze only. Never run the script being reviewed.
- Never overwrite the original. Fixes go to a copy.
- If PSScriptAnalyzer is not installed, say so and carry on with the built-in rules.
