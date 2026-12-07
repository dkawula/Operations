# Test results: seminar kit v1.0

Run 2026-12-07 (after the lab dry run) on PowerShell 7.4.6 + Pester 5.6.1 (Linux), Python 3.12. Every unit test uses mocks or stubs, so the same run works on Windows, a Mac, or a laptop with no domain, tenant or Hyper-V.

| Kit | Tests | Result |
|---|---|---|
| HealthReportKit (Lab 5, 6) | 14 Pester | 14 passed, 0 failed |
| ConnectKit (Lab 9) | 20 Pester | 20 passed, 0 failed (incl. Azure writes refused outside the lab resource group) |
| IntuneDeviceKit (Lab 10) | 14 Pester | 14 passed, 0 failed |
| RunbookKit (Lab 8) | 15 Pester | 15 passed, 0 failed (incl. New-RunbookPlan -WhatIf writes no plan) |
| AzLabKit (Lab 11) | 22 Pester | 22 passed, 0 failed (incl. the fence: own RG + VNet, delete gates; crash-tested by removing the fence: 3 tests fail) |
| CrossLanguageKit (Lab 13) | 3 Pester + 3 Python unittest | 6 passed, 0 failed; PowerShell and Python match the same golden file |
| DemoLabKit (stretch) | 22 Pester | 22 passed, 0 failed |
| AppRegKit (stretch) | 11 Pester | 11 passed, 0 failed |
| WhatIf-Tour (all labs) | 4 Pester | 4 passed, 0 failed: every changing step simulated with -WhatIf against fake Azure/Graph/AD/Hyper-V, no write gets through, every guardrail refuses |
| **Total** | **125 Pester + 3 Python** | **all green** |

Every `.ps1`, `.psm1` and `.psd1` in the kit parses cleanly with the PowerShell 7 AST parser.

## Two real bugs the tests caught while the kit was being built

Both are war stories for M7 and M9.

1. **-WhatIf ate the audit log (RunbookKit).** `Invoke-RunbookPlan -WhatIf` wrote no log at all: `-WhatIf` flowed into `New-Item` and `Add-Content`. Caught by "applies nothing with -WhatIf but still logs the run". Fix: `-WhatIf:$false` on the log writes, with a comment saying why.
2. **The plan hash that changed one run in ten (RunbookKit).** PowerShell 7's `ConvertFrom-Json` turns ISO 8601 strings into `[datetime]`; writing them back drops trailing zeros, so the hash of a saved plan sometimes didn't match the hash it was approved with. Caught by an intermittent failure. Fix: a timestamp format with no `T` that survives the JSON round trip, plus a regression test that saves and re-reads 15 plans. With the old code, that test fails.

## Not run here (needs Windows or a real tenant)

- Windows Sandbox ring (`DemoLabKit/tests/Test-InSandbox.ps1`).
- Windows PowerShell 5.1 (kits are written to be 5.1-compatible: no ternary, no `??`).
- Live calls: AD (HealthReportKit, RunbookKit), Graph/Intune (IntuneDeviceKit), Azure (AzLabKit). Run these against a lab or test tenant before class.

## Run them yourself

```powershell
Get-ChildItem $HOME/Seminar/Kit/Examples -Directory | ForEach-Object {
    if (Test-Path "$($_.FullName)/tests") { Invoke-Pester "$($_.FullName)/tests" -Output Normal }
}
python -m unittest discover -s $HOME/Seminar/Kit/Examples/CrossLanguageKit/tests -p "test_*.py"
```
