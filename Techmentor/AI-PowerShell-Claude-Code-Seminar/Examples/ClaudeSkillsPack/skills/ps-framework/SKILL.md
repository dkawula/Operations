---
name: ps-framework
description: Use when a script is growing past one job, or when starting any new tool. Build it as a framework (module, config, logging, prereqs, menu with -Action, tests) instead of another one-off script.
---

# Build a framework, not another one-off script

## What I want Claude Code to do

1. Start from the same bones every time (the seminar's `Framework-Starter/New-PSFramework.ps1`
   writes them in one go):
   ```
   <Name>/
     <Name>.psd1 / <Name>.psm1     manifest + loader (dot-sources Private then Public)
     Public/                        one exported function per file, approved verbs
     Private/                       helpers: Write-<Name>Log, Invoke-AzCli, Assert-...Fence
   config/<Name>.Config.psd1        EVERY environment value lives here, never in code
   Install-Prereqs.ps1              check, list missing, offer to install (prereq-check)
   <Name>.ps1                       guided menu + headless -Action (menu-and-headless)
   tests/                           Pester 5, mocks only (pester-lock-in)
   logs/                            JSONL log + transcript per run (enterprise-logging)
   CLAUDE.md, README.md, FIXLOG.md, .gitignore
   ```
2. Config loader validates required sections, warns loudly if it targets PROD, and
   refuses values that break the fence (see lab-fence).
3. One function = one job, returns objects (not formatted text), supports
   `-WhatIf` when it changes anything, and throws on errors (no silent `return`).
4. Shared plumbing (logging, sign-in, az wrapper, fence) lives in Private and is
   reused by every Public function. Never copy-paste it.
5. When I add a feature, add it as a function, a menu entry, an `-Action` name and a
   test, in that order, in the same change.
6. Keep the README's function table and the menu in sync with the code.
