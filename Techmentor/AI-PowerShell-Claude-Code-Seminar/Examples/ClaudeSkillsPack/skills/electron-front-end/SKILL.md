---
name: electron-front-end
description: Use when a PowerShell kit needs a desktop front end. Build an Electron app that calls the kit's headless -Action mode and shows the JSON, with WhatIf on by default.
---

# Electron front ends over PowerShell

## What I want Claude Code to do

1. The app never contains the logic. Every button runs
   `pwsh -NoProfile -File Kit.ps1 -Action <Name> ... -OutputFormat Json` and shows the result.
2. Run pwsh with `spawn` and an argument ARRAY, never a built command string
   (no injection). Validate every value from the form before passing it.
3. Show results as a table, the raw JSON on request, and the log path.
4. `-WhatIf` is ON by default. Running for real needs a switch plus the typed
   confirmation from the kit.
5. Show the context banner (account, tenant or subscription, resource group) at the top.
6. Keep `contextIsolation: true` and `nodeIntegration: false`; talk to pwsh through a
   small preload API.
7. Test the bridge with a fake kit script that returns canned JSON.
