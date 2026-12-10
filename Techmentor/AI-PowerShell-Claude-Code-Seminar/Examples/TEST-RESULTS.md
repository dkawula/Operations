# Test results: seminar kit v1.0

Run 2026-12-10 (lab VMs + ClassroomLabKit) on PowerShell 7.4.6 + Pester 5.6.1 (Linux), Python 3.13, Node.js 22. All Pester tests ran in ONE `Invoke-Pester` call. Every unit test uses mocks or stubs, so the same run works on Windows, a Mac, or a laptop with no domain, tenant or Hyper-V.

| Kit | Tests | Result |
|---|---|---|
| HealthReportKit (Labs 6, 7) | 14 Pester | 14 passed, 0 failed |
| ConnectKit (Lab 4) | 20 Pester | 20 passed, 0 failed (incl. Azure writes refused outside the lab resource group) |
| IntuneDeviceKit (Lab 9) | 15 Pester | 15 passed, 0 failed |
| RunbookKit (Lab 8) | 15 Pester | 15 passed, 0 failed (incl. New-RunbookPlan -WhatIf writes no plan) |
| ClassroomLabKit (builds the lab VMs; Lab 10) | 44 Pester | 44 passed, 0 failed (incl. each lab writes only in its own RG, RDP /32 only, no peering, no auto-shutdown, DC has no public IP, password masked and reaches the guest intact, temp copy deleted, typed-confirm delete). The parallel build was also run end to end against a fake `az`: 6 labs Ready |
| ScriptReviewKit (Lab 1) | 25 Pester | 25 passed, 0 failed (incl. a 30-record audit log stays Valid; a tampered line is caught) |
| AzLabKit (take-home) | 22 Pester | 22 passed, 0 failed (incl. the fence: own RG + VNet, delete gates; crash-tested by removing the fence: 3 tests fail) |
| CrossLanguageKit (take-home T2) | 3 Pester + 3 Python unittest | 6 passed, 0 failed; PowerShell and Python match the same golden file |
| AppRegKit (Lab 4) | 19 Pester | 19 passed, 0 failed (incl. Azure role grant refused outside the lab resource group) |
| ClaudeSkillsPack (Lab 3 Part C) | 6 Pester | 6 passed, 0 failed (every skill has frontmatter and a "What I want Claude Code to do" section; installer never overwrites without -Force) |
| ElectronStarter (Lab 11) | 7 node:test | 7 passed, 0 failed (allow-listed actions, -WhatIf by default, typed name for ResetLab, no shell strings) |
| LegalHoldKit (Capstone A) | 11 Pester | 11 passed, 0 failed (incl. refuses self-approval, AI-agent approval and a changed plan; crash-tested: removing the approval check fails a test) |
| LabOpsPython (Capstone B) | 15 Python unittest | 15 passed, 0 failed (incl. parity: the original PowerShell Test-Expect and Python grade() agree on 17 cases) |
| DemoLabKit (stretch) | 22 Pester | 22 passed, 0 failed |
| WhatIf-Tour (all labs, incl. AppRegKit and LegalHoldKit) | 4 Pester | 4 passed, 0 failed: every changing step simulated with -WhatIf against fake Azure/Graph/AD/Hyper-V, no write gets through, every guardrail refuses |
| **Total** | **223 Pester + 18 Python + 7 Node** (2 characterization tests skip unless Weekly-Health-Report.ps1 is present; with it they pass) | **all green** |

Not testable here (needs real Azure): the actual VM build, DC promotion, domain join, installers and Claude Code's installer inside the VM. Every `.ps1`, `.psm1` and `.psd1` in the kit parses cleanly with the PowerShell 7 AST parser.

## Two real bugs the tests caught while the kit was being built

Both are war stories for M6 and M7.

1. **-WhatIf ate the audit log (RunbookKit).** `Invoke-RunbookPlan -WhatIf` wrote no log at all: `-WhatIf` flowed into `New-Item` and `Add-Content`. Caught by "applies nothing with -WhatIf but still logs the run". Fix: `-WhatIf:$false` on the log writes, with a comment saying why.
2. **The plan hash that changed one run in ten (RunbookKit).** PowerShell 7's `ConvertFrom-Json` turns ISO 8601 strings into `[datetime]`; writing them back drops trailing zeros, so the hash of a saved plan sometimes didn't match the hash it was approved with. Caught by an intermittent failure. Fix: a timestamp format with no `T` that survives the JSON round trip, plus a regression test that saves and re-reads 15 plans. With the old code, that test fails.

## Not run here (needs Windows or a real tenant)

- Windows Sandbox ring (`DemoLabKit/tests/Test-InSandbox.ps1`).
- Windows PowerShell 5.1 (kits are written to be 5.1-compatible: no ternary, no `??`).
- Live calls: AD (HealthReportKit, RunbookKit), Graph/Intune (IntuneDeviceKit, AppRegKit), Exchange Online and Graph eDiscovery (LegalHoldKit), Azure (AzLabKit, LabOpsPython). Run these against a lab or test tenant before class.
- The Electron window itself (the bridge is tested; the window was checked with a screenshot).

## Run them yourself

```powershell
Get-ChildItem $HOME/Seminar/Kit/Examples -Directory | ForEach-Object {
    if (Test-Path "$($_.FullName)/tests") { Invoke-Pester "$($_.FullName)/tests" -Output Normal }
}
python -m unittest discover -s $HOME/Seminar/Kit/Examples/CrossLanguageKit/tests -p "test_*.py"
Set-Location $HOME/Seminar/Kit/Examples/LabOpsPython; python -m unittest discover -s tests
Set-Location $HOME/Seminar/Kit/Examples/ElectronStarter; npm test
```
