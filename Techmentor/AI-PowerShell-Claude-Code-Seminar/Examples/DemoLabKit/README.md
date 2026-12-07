# DemoLabKit — workshop reference solution

What the BYOC track looks like at the end of Day 2. Six helper functions that were copy-pasted
17 times across 8 dkawula repos, pulled out of `BigDemo_V7.ps1` (dkawula/Hyper-V, commit
3a87860) into one tested module.

> Reference only. Attendees build their own version with the prompts in the Lab Guide; use this
> folder to catch up if you fall behind, or to compare at the end.

## Quick start
```powershell
Import-Module .\DemoLabKit\DemoLabKit.psd1
$cfg = Import-LabConfig .\config\LabConfig.psd1
.\Start-DemoLab.ps1            # menu
.\Start-DemoLab.ps1 -Action Test
```

## Layout
| Path | What |
|---|---|
| `DemoLabKit\Public\` | Exported functions: Import-LabConfig, Write-LabLog, Confirm-LabPath, New-LabUnattendFile, Wait-LabVMReady, Restart-LabVM |
| `DemoLabKit\Private\` | Get-UnattendChunk, ConvertTo-UnattendPassword, unattend template |
| `config\LabConfig.psd1` | Every value the original hardcoded |
| `tests\DemoLabKit.Tests.ps1` | Ring 0: Pester unit tests with mocks (no Hyper-V needed) |
| `tests\Integration\` | Ring 1: real-file tests, run in Windows Sandbox |
| `tests\Test-InSandbox.ps1` | Stand up sandbox, run, validate, tear down; exit 1 on failure |
| `.github\workflows\pester.yml` | Parse check + unit tests on every push |
| `CLAUDE.md` | The workshop starter house rules |

## Before / after
| Original (BigDemo_V7.ps1) | DemoLabKit |
|---|---|
| `Wait-PSDirect` loops forever | `Wait-LabVMReady -TimeoutSeconds` throws a clear error |
| `New-UnattendFile` hardcodes organization/owner, reads 4 undeclared globals | Everything is a parameter; password from PSCredential, encoded |
| `Restart-DemoVM` restarts anything | `Restart-LabVM` refuses names outside the lab prefix, supports -WhatIf |
| `Write-Log` = 4 x Write-Host | `Write-LabLog` = Write-Information + optional log file |
| Values in the script | `config\LabConfig.psd1` |
| No tests | 18 Pester unit tests, 4 integration tests, sandbox run, CI |

## Status
Tested 2026-11-14 on PowerShell 7.4.6 with Pester 5.6.1: **18 unit and 4 integration tests pass**, and
`tests\Show-CrashTest.ps1` turns exactly one test red when the Restart-LabVM guard is removed. See
`..\TEST-RESULTS.md`. Still to run on Windows before class: `tests\Test-InSandbox.ps1` (Windows Sandbox)
and a pass on Windows PowerShell 5.1.
