# HealthReportKit: reference solution for Labs 6 and 7

The "after" for `Active Directory/Weekly-Health-Report.ps1` in github.com/dkawula/Operations (pinned commit `682693f`).

| Before (2019 style) | After (this kit) |
|---|---|
| `Get-Service -ComputerName` (gone in PowerShell 7) | One `Get-CimInstance Win32_Service` call per DC over WinRM |
| Ping to decide a DC is "up" | `Test-WSMan`, the protocol the checks actually use |
| SMTP relay user and password in the script | `Send-MgUserMail` through Microsoft Graph, no password in code |
| Customer names, addresses, paths hardcoded | `config\HealthReport.psd1` |
| One 120-line script, no functions you can test | Module with 8 functions, comment-based help, `-WhatIf` |
| Never tested | 14 Pester tests with mocks: run on a Mac, no domain needed |

## Run it

```powershell
Import-Module .\ADHealthReport\ADHealthReport.psd1 -Force
Invoke-ADHealthReport -ConfigPath .\config\HealthReport.psd1 -WhatIf     # dry run
Invoke-ADHealthReport -ConfigPath .\config\HealthReport.psd1 -Verbose    # real run, on a domain-joined box
Invoke-Pester .\tests -Output Detailed                                   # 14 tests, no domain needed
```
