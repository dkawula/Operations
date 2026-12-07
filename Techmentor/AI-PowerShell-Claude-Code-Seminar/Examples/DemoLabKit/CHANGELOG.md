# Changelog

## 1.0.0 — workshop reference solution
- Extracted Wait-PSDirect, Restart-DemoVM, Write-Log, Confirm-Path, Get-UnattendChunk and New-UnattendFile from dkawula/Hyper-V BigDemo_V7.ps1 into the DemoLabKit module.
- Fixed: New-UnattendFile ignored -Organization/-Owner (hardcoded values) and depended on undeclared script variables.
- Fixed: Wait-PSDirect looped forever if the VM never answered; Wait-LabVMReady has a timeout.
- Added: LabConfig.psd1, -WhatIf on every state change, VM-prefix guard on restart, encoded unattend password, Pester unit + integration tests, Windows Sandbox harness, CI workflow, menu with -Action.
