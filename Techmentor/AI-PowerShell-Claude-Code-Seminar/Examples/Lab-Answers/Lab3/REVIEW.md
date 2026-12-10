# REVIEW.md: reference answer for Lab 3

Repo: github.com/dkawula/Hyper-V at commit `3a87860`. Every finding below was checked against the
file. Your review will be worded differently and may find more. The three bugs should match.

## GOOD
- [ ] PowerShell Direct (`Wait-PSDirect`, line 80) instead of network remoting: works before the VM has networking.
- [ ] A logging helper (`Write-Log`, line 458) that every build step uses.
- [ ] One prep function per VM role (`Invoke-DemoVMPrep`, `Invoke-NodeStorageBuild`, `Invoke-HCIBuild`): the shape of a module is already there.

## BAD (fix in place)
- [ ] **High · bug** `"[$(VMName)]"` runs a command called `VMName` instead of reading `$VMName`. Lines 111 and 126. Fix: `"[$VMName]"`.
- [ ] **High · bug** `Stage-Labfiles` is defined twice (lines 100 and 115). The second wins and hard-codes `D:\DCBuild\ExtraLabFiles`. Neither is ever called.
- [ ] **High · bug** `New-UnattendFile` (line 502) ignores its parameters and reads four variables it was never given: `$unattendSource`, `$Timezone`, `$adminPassword`, `$WindowsKey`.
- [ ] **High · secret** default passwords in the param block: `$adminPassword` (line 52) and `$domainAdminPassword` (line 60).
- [ ] **Medium · deprecated** `New-NetLbfoTeam` for Hyper-V switches (lines 697, 703, 814, 820, 900, 906). LBFO isn't supported for Hyper-V virtual switches on Server 2022/2025: use Switch Embedded Teaming (`New-VMSwitch -EnableEmbeddedTeaming`).
- [ ] **Medium · deprecated** Nano Server image build (lines 537-543): Nano Server is container-only since Windows Server 1709.
- [ ] **Low · style** unapproved verbs: `Create-DemoVM`, `Stage-Labfiles`, `Build-Internet`.

## UGLY (redesign)
- [ ] One 1,699-line script: functions, config and the build all in one file.
- [ ] VM build blocks repeated by copy-paste (lines 1009-1260) instead of one data table driving one function.
- [ ] Settings live in script-scope variables that functions read implicitly (see `New-UnattendFile`).

## Top 5, in order
1. Fix `"[$(VMName)]"` (lines 111, 126).
2. Delete the duplicate `Stage-Labfiles`, or delete both if nothing should call it.
3. Pass `New-UnattendFile` its inputs as parameters.
4. Move passwords out of the param defaults: prompt with `Get-Credential` or read from a vault.
5. Replace LBFO with SET for Server 2025.
