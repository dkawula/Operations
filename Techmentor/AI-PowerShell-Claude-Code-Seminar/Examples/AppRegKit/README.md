# AppRegKit — Entra app registrations as code (workshop reference)

Frameworking example for M3 (Lab 4). The setup work app development needs (app registration,
redirect URIs, API permissions, certificate credential, service principal) done from a
config file, safely, the same way every time. It's also the front and back half of
recipe 3: a dedicated app your admin scripts sign in through, so every run is a named,
MFA-checked sign-in you can report on.

> Use a **test tenant**. Creating app registrations needs Application.ReadWrite.All (or the
> Application Developer / Cloud Application Administrator role). Application permissions
> need admin consent in the portal or by an admin.

## Quick start
```powershell
.\Install-Prereqs.ps1                                       # bootstrap: check + offer to install
Import-Module .\AppRegKit\AppRegKit.psd1
Connect-AppRegKit -Scopes Application.ReadWrite.All         # MSAL sign-in, type the tenant name
$cfg = Import-PowerShellDataFile .\config\apps.psd1
$cfg.Apps | ForEach-Object { New-AppRegistrationFromConfig -App $_ -WhatIf }
$cfg.Apps | ForEach-Object { New-AppRegistrationFromConfig -App $_ }   # IDs land in .\out\*.json
```

## Recipe 3, end to end
```powershell
# 1. A dedicated app for your team's admin scripts
New-AdminScriptsApp -DisplayName 'Admin Scripts - Lab' -DelegatedPermissions User.Read
# 2. In Entra: a Conditional Access policy targeting that app, requiring MFA
# 3. Every script signs in through it
Connect-MgGraph -ClientId <clientId> -TenantId <tenantId> -Scopes User.Read
# 4. Who ran what, and was MFA required?
Connect-AppRegKit -Scopes AuditLog.Read.All
Get-AppSignInReport -ClientId <clientId> -Days 7 | Format-Table
```

## Safety rails built in
| Rail | Where |
|---|---|
| Interactive MSAL sign-in, no secrets | Connect-AppRegKit |
| Show tenant, type its name, block PROD patterns | Connect-AppRegKit |
| -WhatIf on every change | New-AppRegistrationFromConfig, Remove-AppRegistrationSafely |
| Idempotent: update, never duplicate | New-AppRegistrationFromConfig |
| Certificates only (non-exportable, user store), never client secrets | CreateCertificate in config |
| Typed name to delete | Remove-AppRegistrationSafely |
| Permission names resolved in your tenant, no hardcoded GUIDs | Resolve-GraphPermission |

## Tests
`Invoke-Pester .\tests` — every Graph call is mocked; no tenant needed.

## Status
Tested 2026-11-14 on PowerShell 7.4.6 with Pester 5.6.1: **11 tests pass**, every Graph call mocked.
The first run failed 5 tests and found two real bugs, now fixed (see `..\TEST-RESULTS.md`).
Still to do before teaching: a -WhatIf pass, then a run-twice pass, against a test tenant.
