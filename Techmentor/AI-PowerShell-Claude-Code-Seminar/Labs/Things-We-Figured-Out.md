# Things We Figured Out: the recipe catalog

Thirty-one problems solved over a year of building PowerShell tools with Claude Code (lab kits, S2D tooling, Defender XDR labs, app registration kits, Electron front ends). Each one is a **recipe**: the problem, the prompt that gets there, and what you should get back. Steal them.

**This list grows.** To add one, copy the template at the bottom.

| # | Recipe | Module |
|---|---|---|
| 1 | The "are you sure that's the right tenant?" gate | M9 |
| 2 | Prereq check that offers to install what's missing | M10 |
| 3 | Named, MFA-backed sign-in so every action shows in Entra logs | M10 |
| 4 | Device-code sign-in for headless and remote shells | M10 |
| 5 | `az` failed but the script said "done" | M9 |
| 6 | Configure Azure VMs with no RDP or SSH (`az vm run-command`) | M12 |
| 7 | Typed-confirmation destroy | M9 |
| 8 | Echo the command before you run it | M15 |
| 9 | Menu for humans, `-Action` for machines | M15 |
| 10 | Pull every hardcoded value into a .psd1 | M6 |
| 11 | Parse-check hook that catches real bugs | M7, M13 |
| 12 | Test destructive code against a simulator | M7, M12 |
| 13 | Scrub tenant and customer names before you publish | M15 |
| 14 | Retired Intune/AzureAD modules to the Graph SDK | M11 |
| 15 | LBFO team to Switch Embedded Teaming | M3 |
| 16 | Nano Server lab build to Server 2025 | M3 |
| 17 | Domain join fails in Azure: DNS per machine, not per VNet | M12 |
| 18 | Silent data corruption: the vanishing backslashes | M5 |
| 19 | "I fixed it but nothing changed": a running script doesn't reload | M6 |
| 20 | A desktop app over pure PowerShell | M14 |
| 21 | Turn a folder of queries into a CI-ready runner | M5 |
| 22 | Generate architecture diagrams from the code | M14 |
| 23 | Scaffold a framework, not a script | M13 |
| 24 | Entra app registrations as code | M10 |
| 25 | Your scripts' own app: MFA-enforced and auditable | M10 |
| 26 | A Bash deny rule silently turned PowerShell off | M8 |
| 27 | -WhatIf ate the audit log | M9 |
| 28 | The flaky test that was a real bug (JSON dates) | M7 |
| 29 | Get-Service -ComputerName is gone in PowerShell 7 | M6 |
| 30 | Send-MailMessage with a relay password, to Graph | M6, M11 |
| 31 | Headless Claude inside a PowerShell loop | M5, M13 |

---

### 1. The "are you sure that's the right tenant?" gate
**Problem:** the Azure CLI stays signed in to whatever you used last. We started a lab deploy while it was still pointed at a *customer* subscription. Nothing broke, by luck.
**Prompt:**
> Before this script changes anything in Azure, add a function `Confirm-AzContext` that shows the current tenant, subscription name and ID, and signed-in account in a box. Options: Enter = keep, L = log in again and pick a subscription from a numbered list, Q = quit. Then, right before any deploy, make me type the subscription NAME exactly. If it doesn't match, stop. Also refuse outright if the name matches anything in `$BlockedSubscriptionPatterns` (default: 'PROD', 'Production').
**You get:** a context box at startup and a typed-name gate before deploys. Copy it into every Azure script you own.

### 2. Prereq check that offers to install what's missing
**Problem:** attendees and colleagues run your script on a machine without the Az CLI, the Graph module or Git, and get a cryptic error 40 lines in.
**Prompt:**
> Add `Test-Prerequisites` and `Install-Prerequisites`. Keep a single table (`$PrereqInstallMap`) of every dependency: name, how to test for it, how to install it (winget ID for CLIs, `Install-Module -Scope CurrentUser` for modules). At startup print found/missing, then offer to install each missing item, then re-test. Never install without asking.
**You get:** one map to maintain, a clean first-run experience.

### 3. Named, MFA-backed sign-in so every action shows in Entra logs
**Problem:** scripts that run under a shared account, a stored secret or a cached token leave no trace of *who* ran them. Security wants every admin action tied to a person, with MFA, in the Entra sign-in logs.
**Prompt:**
> Change this script so it signs in interactively as the person running it, using MSAL through `Connect-MgGraph` (or `Connect-AzAccount`), with only the scopes it needs. No client secrets, no stored passwords. After sign-in, print the account UPN and tenant, and write them into the run log. Explain where I'll see this sign-in in the Entra sign-in logs and how Conditional Access/MFA applies to it.
**You get:** each run is a named, MFA-checked sign-in your security team can audit. Recipe 25 takes it further with a dedicated app your scripts sign in through.

**From this seminar's ConnectKit (Lab 9):** what was built is `Connect-LabTenant`: its own az profile per tenant (`AZURE_CONFIG_DIR`), sign-in by browser or `-DeviceCode` against the configured tenant, a banner with user/tenant/subscription/profile, a wrong-tenant and deny-list check, a case-sensitive typed subscription name, then `Test-MfaToken -Require`, which reads the `amr` claim of your own access token and refuses a single-factor sign-in. Every sign-in and API call appends a JSON line (who, tenant, subscription, auth methods, time; never the token) to `~/.connectkit/logs`. `Get-SignInEvidence` reads your Entra sign-in log and shows `authenticationRequirement` for each sign-in, so you can match the script's log to Entra's.
> Add MFA proof to this script: after sign-in, read the amr claim of my own access token (az account get-access-token, decode the payload only, never print or log the token) and stop if it doesn't include mfa, ngcmfa, fido or rsa. Log user, tenant, subscription and auth methods as one JSON line per run. Pester tests with a fake JWT for both cases.

**What the logs show:** the Entra sign-in log row for the Azure CLI or Microsoft Graph PowerShell app with *Authentication requirement: Multifactor authentication*, at the same minute as the ConnectKit log line. Reference: `Examples\ConnectKit`.

### 4. Device-code sign-in for headless and remote shells
**Problem:** a browser sign-in pop-up can't open in a remote or headless shell ("A window handle must be configured"), and the Azure CLI's own app can't request some Graph scopes (e.g. `ThreatHunting.Read.All`).
**Prompt:**
> Add a `-DeviceCode` switch. When set, sign in with `Connect-MgGraph -Scopes <scopes> -UseDeviceCode` so I can finish sign-in on my phone. Detect when there's no interactive desktop and suggest the switch automatically.

### 5. `az` failed but the script said "done"
**Problem:** `az` is a native command. When it fails it sets `$LASTEXITCODE` but does **not** throw, even with `$ErrorActionPreference = 'Stop'`. Our script printed "KALI done" after the VM create failed.
**Prompt:**
> Find every call to az, git, winget or any other .exe in this script. After each one, check `$LASTEXITCODE` and throw with a clear message if it isn't 0. Wrap it in a helper `Invoke-Native` so it's one line per call.

### 6. Configure Azure VMs with no RDP or SSH
**Problem:** opening RDP/SSH to lab VMs is slow to set up and a security risk.
**Prompt:**
> Configure these Azure VMs using `az vm run-command invoke` only: no RDP, no SSH, no public management ports. Push each guest script from a `guest\` folder, pass parameters safely, and show the output from each VM. Note: Linux run-command uses /bin/sh, so bash scripts need a re-exec line at the top.
**You get:** whole-lab configuration from your desk. Also teach the flip side: this channel runs as SYSTEM, so who holds that Azure role matters.

### 7. Typed-confirmation destroy
**Prompt:**
> Make the destroy option list every resource it will delete, then require me to type the resource group name. Anything else cancels. Support `-WhatIf`.

### 8. Echo the command before you run it
**Problem:** live demos where the audience can't see what's happening.
**Prompt:**
> Add a `Show-Command` helper that prints each command in a distinct colour before it runs, then runs it. Use it for every step that changes something, so the screen teaches as it goes.

### 9. Menu for humans, `-Action` for machines
**Prompt:**
> Give this script a numbered menu for interactive use, and a `-Action <Name>` parameter that runs any single menu item without the menu, for automation or a GUI. Both must call the same functions.

### 10. Pull every hardcoded value into a .psd1
**Prompt:**
> Find every literal value in this script that someone would change for their environment: names, IPs, subnets, VLANs, paths, ISO files, domain names. Move them into `LabConfig.psd1`, grouped by section, and load it with `Import-PowerShellDataFile`. Show me the before/after for 5 examples first.

### 11. Parse-check hook that catches real bugs
**Problem:** two real bugs slipped past us: `"$Location:"` (PowerShell reads `$x:` as a scope/drive qualifier, use `${Location}`), and an **array** splat that bound named parameters by position.
**Prompt:** see M5 in the Prompt Library, then:
> Also warn on: `$name:` inside double-quoted strings, array splatting (`@args` from an array) into functions with named parameters, and functions defined twice in one file.

### 12. Test destructive code against a simulator
**Problem:** you can't practise draining and patching a storage cluster on production.
**Prompt:**
> Split this module into a back end interface with two implementations: `Backend.Live.ps1` (real cmdlets) and `Backend.Sim.ps1` (an in-memory fake cluster that returns realistic objects). Add `-Simulator` to switch. Write Pester tests that run the full workflow against the simulator.

### 13. Scrub tenant and customer names before you publish
**Prompt:**
> Scan every file, including comments and examples, for: tenant names, domain names, subscription IDs, customer or company names `<list>`, emails, internal hostnames. Show me every hit with file:line. Then replace them with neutral values (`lab.local`, `LAB`, `contoso`) and re-scan to prove zero hits.

### 14. Retired Intune/AzureAD modules to the Graph SDK
See Lab 10 in the Prompt Library. The key move: make Claude look cmdlets up on Microsoft Learn (MCP, Lab 9) instead of guessing.

### 15. LBFO team to Switch Embedded Teaming
**Prompt:**
> Read NicConfig_01.ps1. It builds an LBFO team, which Hyper-V on Windows Server 2025 no longer supports for the virtual switch. Rewrite it to create a Switch Embedded Teaming (SET) switch with the same NICs and VLANs, with -WhatIf and a check that the NICs exist first. Show me the before and after side by side.

### 16. Nano Server lab build to Server 2025
**Prompt:**
> Read bigdemo-3nodeS2d.ps1. It builds Nano Server VMs, which Windows Server 2025 no longer offers as a host OS. List every Nano-specific step (image build, packages, unattend), then plan the same lab on Server Core 2025 in steps I can approve one at a time.

### 17. Domain join fails in Azure: DNS per machine, not per VNet
**Problem:** VNet custom DNS only applies after a NIC restart, so a fresh VM still used Azure DNS and couldn't find the domain. Our script also looped over every network adapter and died on a phantom one.
**Prompt:**
> Before joining the domain, set DNS on the VM's real network adapter only (the one with an IPv4 default gateway) to the domain controller first, then wait until the domain's SRV record resolves before calling `Add-Computer`. Don't change VNet DNS.

### 18. Silent data corruption: the vanishing backslashes
**Problem:** 31 KQL queries arrived with every `\` stripped (`C:\tools` became `C:` + tab). They ran without error and matched nothing.
**Prompt:**
> Scan these files for paths and registry keys that look like they lost their backslashes (e.g. `ControlLsa`, `MicrosoftProtect`, tabs inside paths). List each suspect line and the corrected version. Don't fix until I approve.
**Lesson:** "no errors" is not "working". Ask Claude to look for silent failures.

### 19. "I fixed it but nothing changed"
**Problem:** a running `.ps1` (especially a menu loop) keeps the old functions in memory. Edits don't apply until you exit and relaunch.
**Teach it:** when Claude says "fixed", restart the script before you test.

### 20. A desktop app over pure PowerShell
**Prompt:**
> Build a small Electron front end for this module. The app sends only action names over a JSON-lines bridge to a long-running pwsh process; it never sends free-form PowerShell. All logic stays in the module so it still works without the app. Read-only by default.

### 21. Turn a folder of queries into a CI-ready runner
**Prompt:**
> Write `Invoke-QueryFolder.ps1` that runs every file in `queries\`, shows row counts, can export CSV/JSON, and has a `-Test` mode that prints PASS/EMPTY/FAIL from an `// expect:` comment in each file and exits 1 on any FAIL.

### 22. Generate architecture diagrams from the code
**Prompt:**
> Read the config and build scripts and draw the lab topology as an SVG: hosts, networks with subnets and VLANs, and what connects to what. Use only values from the config file. Regenerate it whenever the config changes.

### 23. Scaffold a framework, not a script
**Problem:** every kit we built (lab kits, S2D tooling, the KQL runner, app registration kits) ended up with the same bones, rebuilt by hand each time: module, config, bootstrap installer, menu with -Action, tests, CI, CLAUDE.md.
**Prompt:** run `Examples\Framework-Starter\New-PSFramework.ps1 -Name <Name>`, then:
> Read this scaffold and CLAUDE.md. Add my first real function, `<what it does>`, with a config entry, a menu item, and Pester tests.
**You get:** Claude Code starts from a framework with rails already in place, not a blank file.

### 24. Entra app registrations as code
**Problem:** app registrations get clicked together in the portal: redirect URIs mistyped, a client secret pasted into a script, permissions nobody remembers granting, a duplicate app every time someone retries.
**Prompt:**
> Build a module that reads config\apps.psd1 (each app: name, redirect URIs, Graph permissions by name, certificate subject) and creates or updates the Entra app registrations idempotently with the Graph SDK: look up by display name first, never create a duplicate, certificates only (never a client secret), -WhatIf on everything, and write the app and tenant IDs to apps.json. Pester tests with Graph mocked.
**You get:** `config\apps.psd1` describes every app (redirect URIs, permissions by name, certificate); one command creates or updates them all, idempotently, with -WhatIf, and writes the IDs your app code needs to JSON. No secrets. Reference: `Examples\AppRegKit`.

### 25. Your scripts' own app: MFA-enforced and auditable
**Problem:** admin scripts sign in through the shared Microsoft Graph Command Line Tools app, so you can't target them with Conditional Access or pick them out of the sign-in logs.
**Prompt:**
> Create a single-tenant public-client app registration called 'Admin Scripts' (redirect http://localhost, device code allowed, delegated User.Read). Change our scripts to sign in with Connect-MgGraph -ClientId <its client ID> -TenantId <tenant>. Then write Get-AppSignInReport that lists sign-ins for that app over the last N days: time, user, result, MFA requirement, Conditional Access status, IP, location.
**You get:** a Conditional Access policy can require MFA for exactly your scripts, and one command answers "who ran what, and did they MFA?" The front half (app) and back half (logs) of recipe 3.


### 26. A Bash deny rule silently turned PowerShell off
**Problem:** On Windows with Git Bash installed, we added `Bash(git push --force*)` to deny force pushes. Claude Code then turned its PowerShell tool off for the session, with no warning, because a Bash rule can't restrict PowerShell. Our own starter kit shipped like this.
**Prompt:**
> For every Bash(...) rule in .claude/settings.json, add the matching PowerShell(...) rule, then tell me how to check both tools are still on.
**You get:** paired rules (`Bash(...)` and `PowerShell(...)`); `/permissions` lists both.
**Module:** M8

### 27. -WhatIf ate the audit log
**Problem:** A runbook's dry run wrote no log at all. `-WhatIf` flows down into every cmdlet that supports it, `Add-Content` and `New-Item` included, so the audit trail was "what-iffed" away. A Pester test caught it.
**Prompt:**
> Find every write in this module that is part of logging or auditing, and make it run even under -WhatIf with -WhatIf:$false, with a comment saying why. Add a test that a -WhatIf run still writes the log.
**You get:** logs on every run, real or dry, and a test that keeps it that way.
**Module:** M9

### 28. The flaky test that was a real bug
**Problem:** A plan-hash test failed about one run in ten. PowerShell 7's `ConvertFrom-Json` turns ISO 8601 strings into `[datetime]`, and `ConvertTo-Json` writes them back without trailing zeros, so the hash changed whenever the fraction ended in 0.
**Prompt:**
> This test fails intermittently. Run it 20 times, collect the failures, and find what differs between a passing and a failing run. Don't touch the assertion.
**You get:** the root cause, a timestamp format that survives a JSON round trip, and a regression test that loops.
**Module:** M7

### 29. Get-Service -ComputerName is gone in PowerShell 7
**Problem:** Health-check scripts written for Windows PowerShell 5.1 fail on 7 with "A parameter cannot be found that matches parameter name 'ComputerName'".
**Prompt:**
> Replace every Get-Service -ComputerName in this file with one Get-CimInstance Win32_Service query per server, filtered to the services we need, returning NotFound for a missing service. Keep it working on 5.1 and 7.
**You get:** one round trip per server instead of one per service, and code that runs on both.
**Module:** M6

### 30. Send-MailMessage with a relay password, to Graph
**Problem:** Report scripts mailed through an SMTP relay with the relay password in the file. `Send-MailMessage` is obsolete.
**Prompt:**
> Replace the SMTP block with a Send-HealthReport function that uses Send-MgUserMail from Microsoft.Graph.Users.Actions, supports -WhatIf, builds one recipient per address, and takes From/To from config. No password anywhere. Sign-in is Connect-MgGraph with Mail.Send, or app-only with a certificate for scheduled runs.
**You get:** no secret in the script, and sends that show up in the mailbox's sent items and in Entra sign-in logs.
**Module:** M6, M10

### 31. Headless Claude inside a PowerShell loop
**Problem:** Inventorying 140 scripts one prompt at a time doesn't scale.
**Prompt:** (from PowerShell, not inside Claude)
```powershell
Get-ChildItem *.ps1 | ForEach-Object {
  claude -p "Read '$($_.FullName)'. Reply with ONE line of JSON only: {`"file`":`"$($_.Name)`",`"purpose`":`"...`",`"ps7`":true|false,`"risk`":`"High|Medium|Low`"}" --allowedTools "Read" |
    ConvertFrom-Json
} | Export-Csv inventory.csv -NoTypeInformation
```
**You get:** the AI as a function in your pipeline, returning objects; read-only because `--allowedTools` allows only Read. Wrap `ConvertFrom-Json` in try/catch for the line that isn't JSON.
**Module:** M5, M11

---

## Template for new recipes
```
### N. <Short name>
**Problem:** <what went wrong or what was slow, in 1–2 sentences, ideally a real story>
**Prompt:**
> <the exact prompt>
**You get:** <what a good result looks like>
**Module:** <M#>
```
