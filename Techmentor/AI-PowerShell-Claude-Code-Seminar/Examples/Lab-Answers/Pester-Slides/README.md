# The Pester slides' code (M6), runnable

| File | Slide | Run |
|---|---|---|
| `Get-DiskStatus.ps1`, `Get-DiskStatus.Tests.ps1` | Anatomy of a test (data-driven with -ForEach) | `Invoke-Pester ./Get-DiskStatus.Tests.ps1 -Output Detailed` |
| `Characterize.Tests.ps1` | Pin the old behaviour first | Copy `Weekly-Health-Report.ps1` from the Operations repo (`Active Directory/`) into this folder, then `Invoke-Pester ./Characterize.Tests.ps1 -Output Detailed` |

All 5 tests pass on Pester 5.6.1 (PowerShell 7.4). The mocks slide's code is in `HealthReportKit/tests`.
