# BigDemo_V7.ps1: function map and build order

Reference answer for **Lab 2**. Generated from github.com/dkawula/Hyper-V at commit `3a87860`
by reading the script's syntax tree (function definitions and who calls whom), then checked by hand.
Yours will be worded differently. The line numbers and the call graph should match.

## Functions (18 definitions, 17 names)

| Line | Function | Calls | Notes |
|---|---|---|---|
| 80 | Wait-PSDirect | Write-Log | Waits until PowerShell Direct answers inside a VM |
| 100 | Stage-Labfiles | Wait-PSDirect | **Defined twice.** Never called |
| 115 | Stage-Labfiles | Wait-PSDirect | Second definition wins; hard-codes `D:\DCBuild\ExtraLabFiles`. Never called |
| 130 | Build-Internet | Wait-Sleep, Restart-DemoVM, Wait-PSDirect | Configures the Internet router VM |
| 418 | Wait-Sleep | | Progress-bar sleep |
| 433 | Restart-DemoVM | Write-Log | |
| 446 | Confirm-Path | | |
| 458 | Write-Log | | |
| 472 | Clear-File | | |
| 485 | Get-UnattendChunk | | |
| 502 | New-UnattendFile | Get-UnattendChunk, Clear-File | Reads script-scope variables, not its parameters |
| 533 | Initialize-BaseImage | New-UnattendFile, Clear-File | Dot-sourced at line 1001 |
| 574 | Invoke-DemoVMPrep | Write-Log, Clear-File | Creates each VM's disk and config |
| 612 | Create-DemoVM | Wait-PSDirect, Restart-DemoVM | Unapproved verb `Create` |
| 646 | Invoke-NodeStorageBuild | Create-DemoVM, Clear-File, Wait-PSDirect, Restart-DemoVM | S2D nodes |
| 731 | Invoke-ComputeNodePrep | Write-Log, Clear-File | Hyper-V nodes |
| 766 | Initialize-ComputeNode | Create-DemoVM, Wait-PSDirect, Restart-DemoVM | |
| 849 | Invoke-HCIBuild | Create-DemoVM, Clear-File, Wait-PSDirect, Restart-DemoVM | HCI nodes |

A second `function Initialize-ComputeNode` at line 1359 is inside a `<# ... #>` comment block, so it doesn't count.

**Never called:** `Stage-Labfiles` (both copies).

## Build order

```mermaid
flowchart TD
    A[Confirm-Path: lab folders<br/>lines 995-996] --> B[Initialize-BaseImage<br/>line 1001: base VHDX + unattend]
    B --> C[Invoke-DemoVMPrep x16<br/>lines 1009-1025: disks for every VM]
    C --> DC1[Domain Controller 1<br/>Create-DemoVM line 1030]
    DC1 --> SVC[Veeam Backup, 5nine MGR,<br/>Deployment Server, DHCP Server]
    SVC --> RTR[Internet Router<br/>Create-DemoVM + Build-Internet line 1169]
    RTR --> DC2[Domain Controller 2]
    DC2 --> MGMT[Management Console<br/>line 1242]
    MGMT --> S2D[Invoke-NodeStorageBuild x4<br/>lines 1268-1271: S2D nodes]
    S2D --> HCI[Invoke-HCIBuild x4<br/>lines 1332-1335]
    HCI --> HVP[Invoke-ComputeNodePrep x8<br/>lines 1555-1562]
    HVP --> HV[Initialize-ComputeNode x8<br/>lines 1577-1584: Hyper-V nodes]
```
