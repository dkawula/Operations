# RunbookKit: plan, approve, apply, undo (reference solution for Lab 8)

"The AI proposes, a human approves, the machine executes, the log remembers."

```
New-RunbookPlan  ->  plan-<id>.json (read-only discovery, MaxTargets enforced, hashed)
Approve-RunbookPlan  ->  a DIFFERENT person signs the exact hash (two-person rule)
Invoke-RunbookPlan  ->  refuses if unapproved, edited, or expired; -WhatIf per target; stops on failure; JSONL log
Undo-RunbookRun  ->  reverses what the log says was applied, newest first
```

Guardrails and where they live:

| Guardrail | Where |
|---|---|
| Runbooks are data, handlers are reviewed code | `runbooks\*.psd1` can only name a handler in `Private\Handlers.ps1` |
| Blast radius | `MaxTargets` in the runbook, checked at plan time |
| Two-person rule | `RequireTwoPerson`, checked in `Approve-RunbookPlan` |
| Tamper check | SHA256 of the plan, checked at approve and at apply |
| Stale approval | `ApprovalExpiresHours` |
| Dry run | `-WhatIf` on every step |
| Audit + undo | JSON-lines run log, `Undo-RunbookRun` |
| Claude can plan, never approve | `.claude\settings.json` deny rules |

```powershell
Import-Module .\RunbookKit\RunbookKit.psd1 -Force
$plan = New-RunbookPlan -RunbookPath .\runbooks\Disable-StaleComputers.psd1 -OutputPath .\plans
Get-RunbookPlan -PlanPath $plan | Select-Object -ExpandProperty Targets
# a second admin:
Approve-RunbookPlan -PlanPath $plan
Invoke-RunbookPlan -PlanPath $plan -LogPath .\logs -WhatIf
Invoke-RunbookPlan -PlanPath $plan -LogPath .\logs
Invoke-Pester .\tests -Output Detailed     # 14 tests, no AD needed
```
