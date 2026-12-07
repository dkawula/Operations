# AzLabKit: a throwaway Azure lab with safety rails (reference solution for Lab 11)

A small, teachable cut of how the instructor's full lab kit builds a whole Azure range from one PowerShell menu:
az CLI for the control plane, `az vm run-command` for everything inside the VMs, and rails on every step.

| Rail | Function |
|---|---|
| Look before you build: who am I, which subscription | `Get-AzLabContext` |
| Deny-listed subscriptions (prod, customer) refused outright | `Assert-AzLabTarget` |
| Type the subscription name to spend money | `Assert-AzLabTarget` |
| **The fence:** the lab lives in its OWN new resource group (name must start `rg-` and contain `lab`) | `Import-AzLabConfig`, `Assert-AzLabFence` |
| Never builds into an existing group the kit didn't create (`createdBy=AzLabKit` tag) | `Assert-AzLabFence` |
| Its own private VNet (10.250.0.0/16) in the lab group, never peered; public ranges refused | `New-AzLab`, `Import-AzLabConfig` |
| Every write is scoped to the lab resource group (a test checks every az command) | `New-AzLab` |
| Tags: owner, purpose, expires, createdBy | `New-AzLab` |
| RDP open to your IP /32 only, VM created with no default rule | `New-AzLab` |
| Auto-shutdown every night | `New-AzLab` |
| Guest config without RDP or open ports, script passed as @file | `Invoke-AzLabGuestScript` |
| Every az call checked for `$LASTEXITCODE`, output parsed as JSON | `Invoke-AzCli` (private) |
| `-WhatIf` on every create and delete | all |
| Delete only the lab group: must be tagged `createdBy=AzLabKit` and `purpose=training`, have no locks and no peered VNet; shows what's inside; you type the name | `Remove-AzLab`, `Assert-AzLabFence` |
| Claude can never delete: `.claude/settings.json` denies `Remove-AzLab`, `az group/resource/lock delete`, VNet peering and `az login`, and asks before any create | `.claude/settings.json` |

```powershell
az login
az account set --subscription "<your LAB subscription>"
Import-Module .\AzLabKit\AzLabKit.psd1 -Force
New-AzLab -ConfigPath .\config\AzLab.psd1 -AdminPassword (Read-Host -AsSecureString 'VM admin password') -WhatIf
New-AzLab -ConfigPath .\config\AzLab.psd1 -AdminPassword (Read-Host -AsSecureString 'VM admin password')
Invoke-AzLabGuestScript -ConfigPath .\config\AzLab.psd1 -ScriptPath .\guest\Configure-Guest.ps1
Get-AzLabStatus -ConfigPath .\config\AzLab.psd1
Remove-AzLab -ConfigPath .\config\AzLab.psd1          # when you are done: this is a billable lab
Invoke-Pester .\tests -Output Detailed                # no Azure needed
```
