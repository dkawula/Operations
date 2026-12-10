---
name: az-in-powershell
description: Use when PowerShell calls the Azure CLI (az). Wrap it once, check exit codes, make builds idempotent and push guest scripts as files.
---

# Calling az from PowerShell safely

## What I want Claude Code to do

1. Route every az call through ONE private wrapper (`Invoke-AzCli`) that:
   - adds `--only-show-errors -o json`,
   - checks `$LASTEXITCODE` and THROWS with the az error text,
   - returns parsed JSON.
2. Make builds idempotent: `show` first, create only what is missing, so a
   re-run after a failure is safe.
3. Normalise region names (`'Canada Central' -replace '\s','' | ToLower`).
4. Resolve marketplace image SKUs at run time instead of hard-coding, and filter
   out the ones that do not fit (for example `*arm64*` on an x64 VM size).
5. For `az vm run-command`, write the guest script to a temp `.ps1` and pass
   `--scripts "@path"`. Never `-EncodedCommand` or one huge inline string: big
   scripts overflow the Windows command-line limit and fail silently in a second.
6. Set `$env:PYTHONWARNINGS='ignore'` to hide the CLI's harmless Python warnings.
7. Keep the summary honest: collect failures in a list and print it at the end.
   Never print "done" for a step whose az call failed.
