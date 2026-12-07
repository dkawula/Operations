# IntuneDeviceKit: reference solution for Lab 10

The "after" for `Office365/IntuneDeviceManagement.ps1` in github.com/dkawula/Operations (pinned commit `682693f`).

| Before | After |
|---|---|
| `Install-Module AzureAD` + ADAL token in `$global:authToken` (both retired) | `Connect-MgGraph` with least-privilege scopes, or app-only with a certificate |
| Raw `Invoke-RestMethod` against `/beta` | Microsoft Graph PowerShell SDK v1.0 cmdlets |
| Device name hardcoded in a `Where` clause | `-DeviceName` parameter |
| Wipe / retire / delete chosen by commenting lines in and out | `-Action` is a ValidateSet, `-WhatIf` everywhere, typed device name for Retire and Wipe |
| `Read-Host` menu, `Write-Host` output | Objects on the pipeline: export to CSV/JSON, pipe into actions |
| Never tested | 14 Pester tests: no tenant needed |

## Install the Graph modules (only the ones we use)

```powershell
Install-Module Microsoft.Graph.Authentication, Microsoft.Graph.Users, Microsoft.Graph.DeviceManagement, Microsoft.Graph.DeviceManagement.Actions -Scope CurrentUser
```

## Use it (TEST tenant first)

```powershell
Import-Module .\IntuneDeviceKit\IntuneDeviceKit.psd1 -Force
Connect-IntuneKit                                     # read-only
Get-StaleManagedDevice -Days 45 | Export-ManagedDeviceReport -Path .\stale.csv
Connect-IntuneKit -Mode Act                           # adds PrivilegedOperations
Get-UserManagedDevice -UserPrincipalName alex@contoso.example -DeviceName LAPTOP-0042 |
    Invoke-ManagedDeviceAction -Action Sync -WhatIf
```
