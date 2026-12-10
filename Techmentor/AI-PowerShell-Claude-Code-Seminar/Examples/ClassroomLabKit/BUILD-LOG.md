# How this kit was built: a real vibe-coding log

ClassroomLabKit was written with Claude Code the night before the seminar, then run for real against Azure to build the six classroom labs. This log is the honest record of that build: what the instructor typed, what broke, why, how it was fixed, and what each fix teaches about prompting.

Nothing here is staged. The prompts are quoted as typed, typos included. Times are the instructor's local time (Mountain), Wed Dec 9 to Thu Dec 10, 2026. Newest entries are at the bottom. Passwords, subscription IDs, tenant names and IP addresses are left out on purpose.

**How to read an entry:** the prompt, then **Symptom** (what we saw), **Root cause** (what was really wrong), **Fix** (what changed, and where), and **Lesson** (what it teaches you about working with an AI agent).

| # | What happened | Where the fix lives |
|---|---|---|
| 1 | The ask: six fenced labs, one command | the whole kit |
| 2 | "Hybrid licensing approved" | `Build-ClassroomLabInstance.ps1`, config |
| 3 | A placeholder pasted literally | how we write instructions |
| 4 | First real run: all six labs "Failed at network" | `Private/Invoke-AzCli.ps1` |
| 5 | "I'm blind with this": no live progress | `Private/Write-LabLog.ps1`, the build steps |
| 6 | Boot diagnostics vs a hotpatch image | `Build-ClassroomLabInstance.ps1` |
| 7 | The NAT gateway guess, and the human who said no | reverted |
| 8 | DNS: forwarders, VNet DNS, and the join | `guest/Initialize-LabDomain.ps1`, `guest/Join-LabDomain.ps1` |
| 9 | "0 stale": a seed that silently did nothing | `guest/Initialize-LabDomain.ps1`, RunbookKit |
| 10 | `ExecutionPolicyOverride` stops the tools install | `guest/Install-JumpboxTools.ps1` |
| 11 | The instructor's IP was a VPN edge | `Public/Set-ClassroomLabInstructorIp.ps1` |
| 12 | All six READY, but PowerShell 7 and Node.js missing | `guest/Install-JumpboxTools.ps1`, `guest/Initialize-MyProfile.ps1` |
| 13 | `claude` installed but "not recognized" | `guest/Install-JumpboxTools.ps1` |
| 14 | "fix the boot diagnostics thing too" | `Build-ClassroomLabInstance.ps1` |

---

## 1. The ask

The instructor's request, summarised: build one lab per person (the instructor plus five students) by reusing the AzLabKit code. Each lab gets its own resource group to delete at the end and its own VNet. RDP is locked to the instructor's IP, plus each student's IP added to the NSG. Each lab has a Windows Server 2025 domain controller for `claude.lab` and a Windows 11 jumpbox joined to the domain, with Claude Code pre-installed. There is no auto-shutdown. The password is asked for at build time and never stored. Students only sign in with their own Claude plan, and the code that built the lab becomes part of the course (Lab 10).

The standing rule that shaped every line:

> "Anything the we do in Azure I want fenced off to a separate resource group / VNET so nothing can break in prod and we need gates to protect things from accidentlly deleting anything outside the lab."

**Lesson:** state the fence before the feature. Every gate in this kit (deny list, typed subscription name, tags, typed delete, Claude's own deny rules) exists because the fence was in the first prompt, not bolted on later.

## 2. Hybrid licensing

> "Setup the setup script to hybrid licensing approved"

**Fix:** the DC is created with `--license-type Windows_Server` and the jumpbox with `--license-type Windows_Client` (Azure Hybrid Benefit). Both are in `config/ClassroomLab.psd1` (`DcLicenseType`, `JumpLicenseType`), and there's a test that the `az vm create` calls carry them.

**Lesson:** a short prompt works when the intent is unambiguous. "Approved" told Claude that the licensing question was settled, so it didn't have to ask.

## 3. A placeholder pasted literally

**Symptom:** `The subscription of '<lab subscription>' doesn't exist in cloud 'AzureCloud'.`

**Root cause:** the instructions said `az account set --subscription <lab subscription>`, and the placeholder was pasted exactly as written. The account also had several subscriptions with the **same display name**, so the name alone was ambiguous anyway.

**Fix:** give the exact command with the subscription **ID**. The kit still makes you type the subscription name to confirm, and shows the ID beside it.

**Lesson:** when an AI gives you a command, ask for the literal one. Angle-bracket placeholders get pasted. Names aren't unique: IDs are.

## 4. First real run: all six labs "Failed at network"

> "It is idempotent yes?  what is wrong"

**Symptom:** every lab stopped at the network step. The per-lab log said `Conversion from JSON failed ... Unexpected character D`.

**Root cause:** `az` printed a warning on **stderr**, and the wrapper captured `2>&1`, so the warning text was glued to the front of the JSON and the parse failed. The Pester tests mocked `az` with clean JSON, so they couldn't see this.

**Fix:** `Invoke-AzCli` now splits stderr (ErrorRecord objects) from stdout before parsing JSON, and falls back to parsing from the first `{` or `[` line. Re-running the same command picked up where it stopped, because every step checks before it creates.

**Lesson:** mocks prove your logic, not the real tool's output. Ring 0 tests are cheap and fast, but the first real run (Ring 3) is where stderr, warnings and timing show up. Build it idempotent so a fix plus a re-run is all you need.

## 5. "I'm blind with this": no live progress

> "show me the code we use to build this"
> "give me inline status of the lab build every one minute"
> "what is the code waiting on?"
> "For future I would like better verbose output where the script is actually runnign."
> "I'm blind with this."

**Symptom:** long silent waits. Domain controller promotion takes 11 to 15 minutes, and nothing was printed while it ran.

**Root cause:** the six labs build in parallel (`ForEach-Object -Parallel`). From a parallel runspace, only `Write-Host` shows live. Verbose and Information output don't.

**Fix:** `Write-LabLog` writes every line with `Write-Host`, in colour, and also to `logs\labNN.log`. Every step prints **START** with its expected time, **WAIT** on every retry or reboot with the reason, and **DONE** with the actual mm:ss. While it ran, the instructor watched with a one-line loop over the logs and the VMs' run-command status.

**Lesson:** observability is a requirement, so say it in the prompt: "show me START, WAIT and DONE with expected and actual times." The same build feels broken when it's silent and fine when it talks.

## 6. Boot diagnostics vs a hotpatch image

> "Turn on boot diagnostics for this lab as well"

**Symptom:** enabling boot diagnostics on the running DCs failed with `PatchMode must be AutomaticByPlatform for resources created with Hotpatch-compatible images`. A second attempt with `az vm update --set diagnosticsProfile...` failed with `Couldn't find 'diagnosticsProfile'`. Worse, the first loop printed "on" even when the command had failed.

**Root cause:** the Server 2025 Datacenter **Azure Edition** image is hotpatch-compatible, so Azure refuses *any* later VM update unless the VM's patch mode is `AutomaticByPlatform`.

**Fix:** the DC is now created with `--patch-mode AutomaticByPlatform`, and boot diagnostics are switched on for both VMs right after they're created. A boot-diagnostics failure is logged as WAIT and never stops the build. There are tests for both.

**Seen again on the repair re-run (11:48 PM):** the four DCs from the first build still logged `WAIT boot diagnostics not set ... PatchMode must be set to AutomaticByPlatform`, because patch mode is fixed when a VM is created. The build carried on, as designed. A one-time `az vm update --set osProfile.windowsConfiguration.patchSettings.patchMode=AutomaticByPlatform`, then `az vm boot-diagnostics enable`, fixes the old ones.

**Lesson:** check `$LASTEXITCODE` after every native command. A success message that doesn't check is a lie, and it costs you more time than the failure does.

## 7. The NAT gateway guess

> "this feels hung up can we azure CLI and check things?"

The instance view showed the VM agent Ready and the VM running. Claude guessed the cause was outbound internet access (new VNets can default to private subnets) and added a NAT gateway to the kit.

> "nope that is not the issue at all"
> "I just built a lab and we DID NOT need a NAT Gateway you are guessing."

**Root cause:** there was no fault. DC promotion was simply slow and silent (see entry 5). The instructor had built a lab the same way without a NAT gateway that same week.

**Fix:** the NAT gateway was removed completely, along with its test, and the suite went back to green. From then on, every claim came with evidence: a log line, an `az` result, or a doc.

**Lesson:** this is the most important entry in the log. An agent will offer a confident theory, so ask it for the evidence. The person with real experience of the system gets the final say. Push back, revert the guess, and keep going.

## 8. DNS: forwarders, VNet DNS and the join

> "Did we make sure to follow azure lab kit that was the source for this and set the DNS forwarders on the domain controllers to Azure DNS?"
> "Did you point DNS in the VNET to the domain controller?"

**What the kit now does, in order:**
1. **DC forwarder:** `Initialize-LabDomain.ps1` sets `Set-DnsServerForwarder -IPAddress 168.63.129.16 -UseRootHint $false` and reports it in the build log ("DNS forwarder 168.63.129.16").
2. **VNet DNS:** after "domain ready", the host runs `az network vnet update --dns-servers <DC IP>`.
3. **Jumpbox NIC:** before joining, `Join-LabDomain.ps1` sets the NIC that has the default gateway to the DC first and Azure DNS second. This matters because a running VM only picks up a new VNet DNS setting after a DHCP renew or a restart, and a "phantom" adapter makes `Set-DnsClientServerAddress` throw. The script then waits for the domain's `_ldap._tcp.dc._msdcs` SRV record to resolve before it calls `Add-Computer`.

The jumpbox fix was pushed to the instructor's PC **while the build was running**. Guest scripts are read from disk at every run-command, so labs that hadn't reached the join yet used the new version.

**Lesson:** point the agent at your own proven code ("follow AzLabKit"). Your earlier kits already hold the answers you paid for in pain.

## 9. "0 stale": a seed that silently did nothing

**Symptom:** every lab reported `domain ready: 20 users, 12 computers (0 stale)`. Lab 8's runbook disables stale computer accounts, so it would have found nothing to do.

**Root cause:** the seed tried to fake an old logon with `Set-ADComputer -Replace @{ lastLogonTimestamp = ... }` inside a `try { } catch { }`. Microsoft's schema documentation for Last-Logon-Timestamp says: *"This value is set by the system."* Every write failed, and the empty `catch` hid it. Only the counter in the build log gave it away.

**Fix:**
- The seed no longer pretends. It counts the workstations that have **never signed in**.
- RunbookKit's `StaleComputer` handler has a new runbook setting, `IncludeNeverSignedIn`. With it on, a computer is stale when its last logon is older than `InactiveDays` **or** it has never signed in.
- The lab runbook turns it on, and three new tests cover old, recent and never-signed-in accounts.

**Lesson:** an empty `catch { }` is a lie detector with the batteries out. Report counts from the real result, not from your intentions. That counter is what caught this before class.

## 10. `ExecutionPolicyOverride` stops the tools install

At 11:29 PM, lab04 and lab05 failed the tools step:

```
FullyQualifiedErrorId : ExecutionPolicyOverride,Microsoft.PowerShell.Commands.SetExecutionPolicyCommand), try 1 of 5
```

**Root cause:** Azure Run Command runs the script with an execution policy of Bypass for its own session (Process scope). `Set-ExecutionPolicy RemoteSigned -Scope LocalMachine` **does** save the machine setting, then raises "overridden by a policy defined at a more specific scope" as an error. With `$ErrorActionPreference = 'Stop'`, that warning-shaped error ended the script before anything was installed.

**Fix:** the call is wrapped in `try`/`catch`, and only that one error id is ignored. Anything else still stops the script. Registering the every-sign-in task was also made non-fatal, so it reports `FAILED` in the tool list instead of killing the run. The fix reached the instructor's PC at 11:30. The build's retry loop (5 tries, 60 seconds apart) read the fixed script from disk on the next try, so the running build healed itself with no restart. Every other lab picked it up first time.

**Lesson:** design for fix-forward. Idempotent steps, retries with a visible reason, and scripts read fresh at every try mean a bug found at 11:29 PM is fixed in the running build by 11:31.

## 11. The instructor's IP was a VPN edge

> "I need to check my IP and update all the NSG's my global secure access was on and the f's things up."

**Symptom:** the build auto-detected the instructor's public IP and locked RDP on all six labs to it. But Microsoft Entra Global Secure Access was on, so the address the build saw was the Global Secure Access edge, not the instructor's own connection.

**Root cause:** "your public IP" depends on how you're connected right now. A VPN or secure web gateway sends your traffic out from a shared address. If the rule allows that address, it also lets in everyone else who uses the same edge.

**Fix:** a new command, `Set-ClassroomLabInstructorIp -ConfigPath .\config\ClassroomLab.psd1 -IpAddress <ip> [-Lab labNN]`. It **replaces** the source of the `allow-rdp-instructor` rule in each lab's own NSG with a single /32, so the old address stops working, and it leaves students' rules alone. It refuses anything that isn't a single public IPv4 address, honours `-WhatIf`, and is safe while a build is running, because the build reaches the VMs over run-command, not RDP. Four tests cover it.

**Lesson:** "lock it to my IP" is only as good as the IP. Check it in the same state you'll connect from, and make changing it one safe command, not six hand-typed rule edits at midnight.

## 12. All six READY, but PowerShell 7 and Node.js missing

> "looks like we are stuck at login on the jumpbox to the domain"

At 11:39 to 11:41 PM all six labs reported READY. The first sign-in to lab00 sat on "Welcome" (Windows building a brand-new domain profile), and reading the full tool list in the logs showed three problems in every lab:

```
PowerShell 7                 FAILED: No asset matching win-x64\.msi$ in PowerShell/PowerShell
Node.js LTS                  FAILED: The remote server returned an error: (400) Bad Request.
Profile (CLAUDE\labadmin)    no result yet: it runs again at first sign-in
```

**Root causes:**
- **PowerShell 7:** the script took the *latest* GitHub release and looked for an MSI. PowerShell 7.7 (November 2026) ships **MSIX only**, and the PowerShell team's own post says MSIX doesn't yet support system-level installs. The pattern was right for every release before 7.7, and wrong the night we ran it.
- **Node.js:** `Invoke-RestMethod ... | Where-Object { $_.lts }` in **Windows PowerShell 5.1** (which is what Run Command uses) passes a JSON array down the pipeline as *one* object. The filter let the whole list through, `.version` became every version joined together, and the download URL was garbage. PowerShell 7 doesn't do this, which is why it never showed up on a PowerShell 7 workstation.
- **Claude Code and repos:** the one-shot task that runs as claude\labadmin finished without writing its result, and the script kept no evidence of why.

**Fix:**
- PowerShell is pinned to the newest stable **7.6.x** (the LTS line, which still ships an MSI).
- Node's index is saved to a variable before filtering, and the version is checked against `^v\d+\.\d+\.\d+$` before it's used in a URL.
- The profile script now writes a transcript to `C:\ClassroomLab\logs\profile-<user>.log`, and the tool list shows the task's exit code.
- To apply the fixes, re-run `New-ClassroomLab`. It's idempotent, so it skips everything that exists and goes straight to the tools.

**Lesson:** "latest" is a moving target. The night before class is when a vendor changes its packaging. Pin to a supported line (LTS) for anything you install unattended. And test guest scripts in the PowerShell they actually run in: Run Command means Windows PowerShell 5.1, not 7.

## 13. `claude` installed but "not recognized"

> "doesn't look like claude installed"
> "doesn't look like the repos came down either maybe because GIT isnt' installed yet"
> "Looks like a pathing issue"

**Symptom:** in a fresh Seminar window on lab00 (PowerShell 7.6.11, with all three repos cloned at 11:51), `claude` gave "The term 'claude' is not recognized".

**Evidence, not guesses:** `Test-Path $HOME\.local\bin\claude.exe` returned **True**, and the installer's own log ended with:

```
Claude Code successfully installed!  Version: 2.1.341  Location: C:\Users\labadmin\.local\bin\claude.exe
Setup notes: Native installation exists but C:\Users\labadmin\.local\bin is not in your PATH.
```

Git was never the problem: it was installed at 11:31.

**Root cause:** Claude Code installs per user into `~\.local\bin`, and the kit's setup script adds that folder to the user's PATH. But the instructor was already signed in when that happened. Every window opened from that desktop inherits the desktop's PATH from sign-in time, so none of them could see the new folder.

**Fix:** the installer, which runs as SYSTEM, now adds a few lines to the all-users profile for both PowerShell 7 and Windows PowerShell. If `~\.local\bin` exists and isn't on this window's PATH, the profile adds it. Every PowerShell window for every user now finds `claude`, whenever it was installed. The installer also waits properly for the per-user setup: it counts "Queued" as not finished, and never unregisters a task that's still running. Pester tests cover both. On a machine where you're already signed in, signing out and back in also fixes it.

**Lesson:** "it didn't install" and "it isn't on PATH" look the same at the prompt. Ask for the one-line test (`Test-Path`) and the installer's own log before changing anything. The installer even told us the answer in its setup notes.

## 14. "fix the boot diagnostics thing too"

**Symptom:** on the repair re-run, the DCs from the first build logged `WAIT boot diagnostics not set ... PatchMode must be set to AutomaticByPlatform` (see entry 6).

**Fix:** when boot diagnostics fail with that message, the build now sets `osProfile.windowsConfiguration.patchSettings.patchMode=AutomaticByPlatform` (with automatic updates on) on that VM, then enables boot diagnostics again. New DCs get the right patch mode at create time, so this only touches DCs built before the fix. There's a Pester test for the repair path, and it stays non-fatal.

**Lesson:** a warning you've learned to ignore is a fix you haven't written yet. If the build can repair it, make the build repair it.

---

## Prompt patterns that worked

- **Fence first.** Say what must never be touched before you say what to build.
- **Ask for the literal command.** Not a placeholder, not a description.
- **Ask what it's waiting on.** "What is the code waiting on?" gets a precise answer: which step, which VM, what it checks.
- **Demand evidence, not theories.** "You are guessing" is a valid and useful prompt.
- **Point at your own proven code.** "Follow AzLabKit" carried years of lessons into a new kit in one sentence.
- **Make observability a requirement.** "I'm blind with this" turned into START/WAIT/DONE lines that every later build benefits from.
