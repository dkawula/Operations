# CLAUDE.md — PowerShell house rules (workshop starter)

<!--
HOW TO USE THIS FILE
Copy it into the root of your script's folder and name it CLAUDE.md.
Claude Code reads it automatically at the start of every session, so you
don't have to repeat yourself in every prompt.

This is the "year of context in one file": the rules our instructor's
Claude Code learned the hard way. Edit anything in [brackets] to fit you.
Delete rules you disagree with. Add your own as you learn.
-->

## Who I am and what this code is
- I'm a [Windows Server / Hyper-V / M365] admin. I script, but I'm not a full-time developer. Explain changes in plain words.
- This folder holds [describe the script: what it builds or fixes, where it runs].
- Target platform: Windows Server 2025 and Windows 11, PowerShell 7.4+. [If it must also run on Windows PowerShell 5.1, say so here: then no ternary `? :`, no `?.`, no `??`.]

## How to work with me
- Plan first. For any change bigger than a few lines, show me the plan and wait for "go".
- Show the exact command before you run anything that changes a system.
- Small steps. One logical change per commit, on a branch, never on main.
- When you're unsure what I want, ask one question rather than guessing.
- Never claim something works unless you ran it. Say "untested" when it is.

## PowerShell style
- Approved verbs only (`Get-Verb`). Full cmdlet names, no aliases (`Where-Object`, not `where` or `?`).
- Every function: `[CmdletBinding()]`, a typed `param()` block, comment-based help with at least one `.EXAMPLE`.
- Anything that changes state: `[CmdletBinding(SupportsShouldProcess)]` and `$PSCmdlet.ShouldProcess()`, so `-WhatIf` works.
- Settings go in a `.psd1` config file, never hardcoded: names, IPs, paths, VLANs, ISO locations.
- Use `Write-Verbose` / `Write-Information` for progress, `Write-Output` for data. Avoid `Write-Host` except for menus.
- Use `try/catch` with `-ErrorAction Stop`. Never hide errors with `-ErrorAction SilentlyContinue` unless you explain why on that line.
- Wait on a condition, not a fixed `Start-Sleep`.
- Straight quotes and hyphens only. Replace any smart quotes or en-dashes you find.
- Splat with a hashtable (`@{Name = 'x'}`) when calling functions with named parameters, never an array.
- Native tools (`az`, `git`, `winget`) don't throw on failure: check `$LASTEXITCODE` after every call.

## Safety rails (non-negotiable)
- No passwords, keys, tenant IDs, subscription IDs or customer names in code. Use `Get-Credential`, `Read-Host -AsSecureString`, or Microsoft.PowerShell.SecretManagement.
- Before anything touches Azure or Microsoft 365: show the current tenant/subscription/account and make me type its name to continue.
- Anything destructive (delete, wipe, destroy, reset) needs a typed confirmation of the target, not just Y/N.
- Write a transcript or log for every run that changes something.
- Check prerequisites at startup (modules, CLIs, admin rights), list what's missing, and offer to install it.
- [Production names that must never be targeted: PROD, ...]

## Testing
- Parse-check every .ps1 you edit: `[System.Management.Automation.Language.Parser]::ParseFile(...)`.
- Write Pester tests for new functions. Mock anything destructive (`Remove-*`, `Stop-*`, `Invoke-*Wipe*`).
- Run the tests after each change and fix failures before moving on.

## Git
- Branch name: `feature/<short-name>` or `fix/<short-name>`.
- Commit messages: what changed and why, in one line, then details.
- Never commit secrets, logs, `config.json`, `*.bak`.
