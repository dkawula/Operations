---
name: prereq-check
description: Use when a kit depends on CLIs or modules. Check every prerequisite at start, show a clear table, and offer to install what is missing with my consent.
---

# Check prerequisites, then offer to install

## What I want Claude Code to do

1. Keep ONE map of prerequisites: name, how to test it, minimum version, and how to
   install it (winget for CLIs, `Install-Module -Scope CurrentUser` for modules,
   brew on a Mac).
2. `Test-Prereqs` runs every test and returns objects: Name, Found, Version, Needed.
   Show them as a table.
3. `Install-Prereqs` installs only what is missing, asks first (or honours -WhatIf),
   and never needs admin rights when a CurrentUser install exists.
4. Check sign-in state too (`az account show`, `Get-MgContext`), not just installs.
5. Run the check at start. If something required is missing, stop with one clear
   line that says what and how to fix it, instead of failing halfway through.
