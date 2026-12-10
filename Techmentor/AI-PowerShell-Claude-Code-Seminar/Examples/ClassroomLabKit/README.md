# ClassroomLabKit: the code that built your lab

Every student in this seminar works in their **own** Azure lab. This kit built all six of them, and it is here for you to read
(Lab 10), test, and reuse.

**How it was really built:** [BUILD-LOG.md](BUILD-LOG.md) is the honest record of building and running this kit with Claude Code the night before class: the prompts as typed, every failure, its root cause and the fix, including the guess the instructor rejected. Read it before Lab 10.

```
  Instructor IP ─┐                       rg-claudelab-lab03   (one resource group per lab, tagged createdBy=ClassroomLabKit)
  Student 3 IP ──┼─ RDP 3389 only ──▶  ┌───────────────────────────────────────────────────────────────┐
                 │   (NSG, /32 rules)  │ vnet-lab03 10.103.0.0/16  (its own network, never peered)      │
                 │                     │   lab03-jump  Windows 11, domain-joined   10.103.1.20 + public IP │
                 │                     │   lab03-dc    Windows Server 2025, DC     10.103.1.10, no public IP│
                 │                     │               domain claude.lab (CLAUDE)                         │
                 │                     └───────────────────────────────────────────────────────────────┘
                 └─ lab00 (instructor), lab01 … lab05: the same, side by side, sharing nothing
```

Sign in to the jumpbox as `claude\labadmin` (the local admin is `.\labadmin`, same password). The password is given out in
class; it is asked for at build time and never stored in this kit.

## What's in the jumpbox

Claude Code (official native installer, per user), PowerShell 7, Git, VS Code, Node.js LTS, Python 3.12, Azure CLI, Pester 5.6.1,
PSScriptAnalyzer, RSAT Active Directory PowerShell. The seminar repos are cloned into `$HOME\Seminar` (`Hyper-V` and `Operations`
on a branch called `workshop` at the pinned commits, and `Kit`). A **Seminar** shortcut on the desktop opens PowerShell 7 there.
The domain has OUs `Lab Users` (20 fictional people), `Groups`, `Workstations` (12 computer objects, WS-001 to WS-012, that have never signed in: Lab 8's runbook counts them as stale)
and `Servers`. Setup logs are in `C:\ClassroomLab\logs` on each VM.

## The rails

| Rail | Where |
|---|---|
| Look before you build: who am I, which subscription | `Get-ClassroomLabContext` |
| Deny-listed subscriptions (prod, customer) refused; type the subscription name to spend money | `Assert-ClassroomLabTarget` |
| Password asked twice, checked for Azure's rules, never stored, never printed (`--admin-password ****` in -Verbose) | `New-ClassroomLab`, `Format-AzArgument` |
| One resource group per lab, `rg-claudelab-labNN`; never builds into a group the kit didn't create | `Get-ClassroomLabPlan`, `Assert-ClassroomLabFence` |
| One VNet per lab, private range, never peered | `Build-ClassroomLabInstance` (a test checks no az command mentions peering) |
| RDP only from /32 addresses: the instructor's (auto-detected) and that student's | `Build-ClassroomLabInstance`, `Add-ClassroomLabAccess`, `Set-ClassroomLabInstructorIp` |
| The DC has no public IP | `Build-ClassroomLabInstance` |
| Boot diagnostics on (managed storage): console screenshot + serial log for every VM | `Build-ClassroomLabInstance` |
| Progress you can read: START / WAIT / DONE lines per lab with expected and actual time, in colour, also in `logs\<lab>.log` | `Write-LabLog` |
| Azure Hybrid Benefit: DC `--license-type Windows_Server`, jumpbox `Windows_Client` (`DcLicenseType`, `JumpLicenseType` in the config) | `Build-ClassroomLabInstance` |
| No auto-shutdown (the labs stay up for the two days; the instructor deletes them after) | by design |
| Guest configuration with `az vm run-command`, script passed as `@file`, values single-quoted so `$` survives, copy deleted | `Invoke-ClassroomGuestScript` |
| Every step checks what exists first: run it again to finish or repair a lab | `Build-ClassroomLabInstance` |
| Labs build in parallel (PowerShell 7); one failure doesn't stop the others | `New-ClassroomLab` |
| Delete only groups tagged `createdBy=ClassroomLabKit` + `purpose=training`, no locks, no peering, typed confirmation | `Remove-ClassroomLab` |
| Claude can't delete: `.claude/settings.json` denies `Remove-ClassroomLab`, any `az … delete`, peering and `az login` | `.claude/settings.json` |

## Instructor: build, run the class, tear down

```powershell
az login
az account set --subscription "<your LAB subscription>"
Import-Module .\ClassroomLabKit\ClassroomLabKit.psd1 -Force

New-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1 -WhatIf            # what it would do; creates nothing
New-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1 -Lab lab00         # your own lab first (~40 min)
New-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1                    # all six in parallel (re-running is safe)

Get-ClassroomLabStatus -ConfigPath .\config\ClassroomLab.psd1 -RdpFolder .\rdp | Format-Table   # IPs + labNN.rdp files
Add-ClassroomLabAccess -ConfigPath .\config\ClassroomLab.psd1 -Lab lab03 -IpAddress 203.0.113.7  # a student's IP
Set-ClassroomLabInstructorIp -ConfigPath .\config\ClassroomLab.psd1 -IpAddress 203.0.113.9  # YOUR IP changed (VPN, Global Secure Access): every lab
New-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1 -Lab lab03         # finish or repair one lab

Remove-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1 -All            # end of Day 2: type DELETE 6 LABS
```

Needs PowerShell 7 and the Azure CLI on your PC, the public seminar repo pushed (the jumpboxes clone it), and about 36 vCPUs of
quota in the region (it checks and warns). Both VMs use Azure Hybrid Benefit (your own Windows Server and Windows 11 licensing). To pay Azure for Windows instead,
set `DcLicenseType = ''` in the config (and for the jumpbox, `JumpImage` to the Server 2025 image). Billable while it runs: delete it when the class is over.

## Run the tests (no Azure needed)

```powershell
Invoke-Pester ./tests -Output Detailed
```

Every az call is mocked at `Invoke-AzCli`, so the tests prove the rails: writes stay inside the lab's group, RDP never opens to
the internet, the DC never gets a public IP, the password reaches the guest intact and the temporary copy is deleted.
