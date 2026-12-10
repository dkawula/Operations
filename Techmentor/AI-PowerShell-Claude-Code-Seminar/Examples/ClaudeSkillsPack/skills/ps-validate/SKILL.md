---
name: ps-validate
description: Use after every PowerShell edit, before you say it works. Parse-check every script and scan for the bugs that parse checks miss.
---

# Validate PowerShell before calling it done

## What I want Claude Code to do after every edit

1. Parse every changed `.ps1/.psm1/.psd1` with the AST parser and report errors:
   ```powershell
   Get-ChildItem -Recurse -Include *.ps1,*.psm1 | ForEach-Object {
     $e = $null
     [System.Management.Automation.Language.Parser]::ParseFile($_.FullName,[ref]$null,[ref]$e) | Out-Null
     if ($e) { "$($_.Name): $($e[0].Message) line $($e[0].Extent.StartLineNumber)" } }
   ```
2. Run PSScriptAnalyzer if it is installed.
3. Run the Pester tests that cover the change.
4. Then scan for the runtime bugs a parse check does NOT catch:
   - assigning to automatic variables: `$pid`, `$host`, `$home`, `$input`,
     `$matches`, `$error`, `$args`, `$pshome` (crashes at run time);
   - `"$name:"` inside a string (PowerShell reads it as a scope). Use `${name}:`;
   - array splatting into named parameters. Always splat a hashtable;
   - `$LASTEXITCODE` not checked after a native command (`az`, `git`, `winget`):
     a native failure does NOT throw, even with `$ErrorActionPreference='Stop'`;
   - PowerShell 7-only syntax (`??`, `?.`, ternary) in code that must run on 5.1;
   - `Select-String -Recurse` (does not exist; pipe Get-ChildItem in);
   - hard-coded `C:\` or `\` paths in code that must run on a Mac. Use
     `[IO.Path]::Combine` and `$HOME`.
5. Tell me which checks you ran and which you could NOT run (for example no 5.1 here).

## Remember

A script that is already running does not pick up edits. Tell me to exit and
relaunch it.
