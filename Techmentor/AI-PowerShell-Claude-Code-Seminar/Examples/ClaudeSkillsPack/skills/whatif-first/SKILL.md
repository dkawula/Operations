---
name: whatif-first
description: Use before writing or running any PowerShell that changes a server, tenant, Azure or AD. Make every change step support -WhatIf, prove it with a simulated run, and never run it live from Claude.
---

# WhatIf first, never live

## What I want Claude Code to do

1. Every function that changes something gets `[CmdletBinding(SupportsShouldProcess)]`
   and wraps each change in `if ($PSCmdlet.ShouldProcess($target, $action)) { ... }`.
2. Reads (Get-*, `az ... show/list`) run outside ShouldProcess, so a -WhatIf run
   still shows real decisions.
3. Before you call the work done, prove it with a SIMULATED run:
   - stub the outside world (az, Graph, AD, WinRM, Hyper-V) with fake functions
     that return canned data, and make every write stub print `WRITE-GOT-THROUGH:`;
   - run the change with `-WhatIf`;
   - show me the `What if:` lines and confirm `WRITE-GOT-THROUGH:` never appears.
4. Do NOT run the change for real: not on my PC, not in Azure, not in a tenant.
   Tell me the exact command and I run it myself after I read the What if output.
5. If a step cannot honour -WhatIf (a native exe, a REST call), say so and add an
   explicit `if ($WhatIfPreference) { Write-Host "What if: ..." ; return }` guard.

## Gotchas you must check

- `ForEach-Object Name` (the member form) obeys -WhatIf and returns nothing.
  Use `$items.Name` instead.
- A plan file, log file or report written by a change function is also a change:
  under -WhatIf, return the object and write no file.

## Done means

A simulated run output that I can read, with no `WRITE-GOT-THROUGH:` line, and a
one-line note of the command I would run for real.
