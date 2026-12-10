# Prompt Library

Every prompt from the Lab Guide in one place, by lab. Copy, paste, adapt. The pattern behind all of them: **goal, context, the shape of the answer, guardrails, then refine.** The short version is on the Prompting Cheat Sheet. Labs 4 and 9 and Capstone A are instructor demos in class; their full build prompts are here so you can run them later on your own test tenant.

# Day 1 · From zero to connected and modernized
## Lab 1 · Your first skill: a script analyzer, built step by step (M1, 60 min)
### Part B: set the stage (5 min)
> I'm a PowerShell professional with [15] years of experience, but I'm new to Claude Code. Today we're building a PowerShell script analyzer together, and I want to understand every line of it. Work in lock-step: one small step at a time. For each step, tell me what you're about to do and why, show me the code, run it, show me the result, and explain anything that's changed since PowerShell 5.1. Then stop and wait until I type "next". Rules: work only in this folder; never change Weekly-Health-Report.ps1, it's my evidence; anything that writes a file supports -WhatIf; it must run on Windows PowerShell 5.1 and PowerShell 7.

> Plan a module called ScriptReview. It will: find problems in a script without running it; write a Markdown report with fix-by-hand guidance; auto-fix only the safe problems into a copy; compare the original and the fixed copy side by side; and log every step for audit. Give me the function list and the first five rules you'd check. Don't write code yet.

### Part C: step 1, find the problems (10 min)
> next: build Invoke-ScriptReview with five rules: aliases, plain-text passwords, Write-Host, commands that don't exist in PowerShell 7, and += inside a loop. Use the PowerShell parser (the AST), not regex, and explain why. Run it on Weekly-Health-Report.ps1 and show me a table: rule, severity, line, message, errors first.

### Part D: step 2, the report and how to fix it by hand (10 min)
> next: Export-ScriptReviewReport. Markdown in reports/: a summary by severity, every finding with its line number, and for each rule a "how to fix it by hand" section with a before and after. Then walk me through the most serious finding and how I would fix it myself.

### Part E: step 3, fix it automatically and compare side by side (10 min)
> next: Repair-ScriptReviewFinding. Only fix what is safe to fix mechanically: aliases, curly quotes and trailing spaces. Write to Weekly-Health-Report.fixed.ps1, never the original. Support -WhatIf, and refuse to write a copy that doesn't parse. Run it with -WhatIf first and tell me what it would change. Wait for my yes.

> next: Compare-ScriptVersion. Show the original and the fixed copy side by side, in the console and as an HTML page with the changed lines highlighted. Then explain three of the changes and why each one is safe.

### Part F: step 4, enterprise logging for audit (10 min)
> next: add enterprise audit logging. Every step (review, report, repair, compare) appends one JSON line to logs/: UTC time, who ran it, which computer, the action, the script's SHA-256 and the result. Never log anything that looks like a secret. Make it tamper-evident: each record carries the hash of the one before, and give me Test-ScriptReviewAuditLog to prove nobody edited it. A -WhatIf run still writes a log line. Add a Pester test for each of these and run them.

### Part G: step 5, make it a skill (5 min)
> next: turn this into a Claude Code skill at .claude/skills/ps-review/SKILL.md, so that /ps-review <script> runs these same steps in this same lock-step order, and never changes the original. Then exit and start claude again so it loads.

> /ps-review "$HOME/Seminar/Operations/Active Directory/Missing_AD_Subnets_Report.ps1"

## Lab 2 · Explain an inherited script (M2, 15 min)
> I inherited BigDemo_V7.ps1. I'm a Windows admin, comfortable with PowerShell but not a developer. Read the whole file and explain it:
> 1. In 5 bullets, what it builds, start to finish.
> 2. A table of every function: name, line number, what it does, what it calls.
> 3. Every value I'd need to change to run it in my own lab, with line numbers.
> 4. Anything dangerous to run as-is.
> Don't change anything.

> Which functions are never called? And draw the build order as a Mermaid flowchart in docs/build-order.md.

## Lab 3 · The good, the bad and the ugly, CLAUDE.md, and the skills pack (M2, 35 min)
### Part A: weak vs strong (10 min)
> review this code

> You are reviewing a PowerShell repo I inherited. These scripts build a nested Hyper-V demo lab (domain controller, routers, management servers) using PowerShell Direct. They were written for Windows Server 2016 in 2016–2019 and I want to modernize them for Windows Server 2025 and PowerShell 7.
>
> Read every .ps1 file. Then give me a review in three sections:
> GOOD: patterns worth keeping, and why.
> BAD: wrong or risky but fixable in place: bugs, hardcoded values, secrets, deprecated features, missing error handling.
> UGLY: structural problems that need a redesign: duplication, monolith files, copy-paste between files.
>
> For every finding give file and line number, a one-line description, and severity (High = breaks or leaks something, Medium = will bite you, Low = style). Count things instead of saying "many".
>
> Look specifically for: real bugs (not just style), duplicate function definitions, variables used inside functions but never passed in, hardcoded passwords/IPs/drive letters/ISO paths, smart quotes, unapproved verbs, Server 2016-only features (Nano Server, LBFO teaming for Hyper-V), and anything that fails on a second run.
>
> Do not change any files. End with a top-5 fix list in the order you'd do them.

> Which of the BAD findings are actual bugs that change behaviour, versus style? Prove each one with the exact line.

> Write the final review to REVIEW.md as a checklist grouped GOOD / BAD / UGLY. Commit it with the message "Add initial review".

### Part B: CLAUDE.md, your house rules (15 min)
> Read CLAUDE.md and every script in this repo. Add a section at the top called "What this repo is" in 5 lines. Then add any conventions my code already follows that aren't in the file yet. Keep it under 120 lines. Show me the diff before saving.

> What are the rules for anything destructive in this repo?

### Part C: Level up: install the instructor's skills pack (10 min)
> Which skills do you have? For each one, tell me in one line when you would use it.

> Add a function to this repo that disables computer accounts that have not logged on in 90 days.

## Lab 4 · No-UI foundations: Entra apps as code, safe sign-in and MCP (M3, instructor demo, 30 min + catch-up)
> Using the microsoft-learn MCP server: what is the least-privileged Microsoft Graph permission to read a user's Intune managed devices, and which one do I need to remote-lock a device? Give me the Learn links. Then read $HOME/Seminar/Kit/Examples/AppRegKit/config/seminar-apps.psd1 and tell me whether the Admin Scripts app asks for anything more than that.

### Take-home: Build ConnectKit
> In plan mode first, then build a module ConnectKit in ./ConnectKit, laid out like HealthReportKit (module folder, config/ConnectKit.psd1, tests), following CLAUDE.md:
> Use-IsolatedAzProfile (sets $env:AZURE_CONFIG_DIR to ~/.azprofiles/<name> and returns the old value so it can be restored);
> Connect-LabTenant (-ConfigPath, -DeviceCode: az login --tenant from config, then show user, tenant, subscription and az profile, refuse the wrong tenant, refuse deny-listed subscriptions like *prod* and *customer*, make me type the subscription name exactly, then require MFA, then write a JSON log line with no token in it; on any failure restore the old az profile);
> ConvertFrom-JwtPayload and Test-MfaToken -Require (read the amr claim of my own token; mfa, ngcmfa, fido or rsa count as MFA);
> Connect-GraphScoped (-Access Read or Act, scopes only from config, -ContextScope Process, warn about extra consented scopes);
> Invoke-LabApi (https only, token from the isolated profile, retry 429 and 503 with back-off, -WhatIf on anything that isn't GET, log every call).
> Every az call goes through one Invoke-AzCli wrapper. Pester tests that mock az and Graph and include: no JWT ever lands in the log, a single-factor sign-in is refused, -WhatIf on DELETE makes no call. Run them and fix until green.

## Lab 5 · Audit and inventory a whole script library (M4, 45 min)
### Part A: the map (10 min)
> This repo is 10+ years of a consultant's real admin scripts. Without reading every file yet, list the top-level folders, how many .ps1 files are in each, and the 10 biggest scripts by line count. Table only.

### Part B: subagents for the deep read (15 min)
> Inventory the folders "Active Directory", "Office365", "MDE", "WDS" and "Veeam". Use a separate subagent per folder so each one reads its files in full. For every .ps1, report one row: Folder, File, Purpose (one line), Touches (AD, Graph, Intune, Exchange, Hyper-V, Veeam, SMTP, file system, registry), Runs on (PS 5.1 only / PS 7 OK / unknown), Retired or deprecated things it uses (AzureAD, MSOnline, ADAL, Get-WmiObject, Send-MailMessage, Get-Service -ComputerName, Win32_Product, etc.), Secrets or customer names in the code (yes/no, line), Risk (High/Medium/Low). Merge the rows into one table in INVENTORY.md, sorted by Risk. Don't change any script.

> From INVENTORY.md, which 5 scripts would you modernize first, and why? Prefer scripts that are still useful, that break on PowerShell 7, or that hold credentials.

## Lab 6 · Git is your undo button: modernize a first script (M5, 45 min)
> Plan how to turn "Active Directory/Weekly-Health-Report.ps1" into a PowerShell module called ADHealthReport in a new folder HealthReportKit. Requirements:
> - Folders: ADHealthReport/Public, ADHealthReport/Private, config, tests. One function per file. A .psd1 manifest.
> - Functions: Import-HealthConfig, Get-DomainControllerList (config list, or discover the forest), Test-DCReachable (WinRM, not ping), Get-DCServiceState (one Get-CimInstance Win32_Service query per DC, replacing Get-Service -ComputerName), Get-DCHealth (one object per DC with a Healthy flag), ConvertTo-HealthReportHtml, Send-HealthReport (Microsoft Graph Send-MgUserMail, no SMTP password), Invoke-ADHealthReport (end to end).
> - Every value that was hardcoded goes in config/HealthReport.psd1. No customer names or addresses anywhere.
> - Must run on PowerShell 5.1 and 7.
> - Leave the original script untouched.
> List the steps, files, and the behaviour changes from the original. No code yet.

> Add -WhatIf to anything that writes a file or sends mail, and make one unreachable DC not stop the report for the others.

> Create a branch called feature/health-report. Carry out the plan one step per commit with a clear message. Stop after each commit and show me the diff.

> Undo the last commit but keep the changes in my working folder so I can look at them.

## Lab 7 · Agentic testing: Claude writes, runs and fixes the tests (M6, 75 min)
### Part A: the agent loop (30 min)
> Write Pester 5 tests in HealthReportKit/tests/ADHealthReport.Tests.ps1 for every public function. These tests must run on any machine, even one without the AD module, CIM remoting or the Graph SDK: in BeforeAll, create stub functions for Test-WSMan, Get-CimInstance and Send-MgUserMail when they don't exist, so they can be mocked. Test at least: config loads; missing Services throws; mail on with no From throws; configured DC list is used; forest discovery is used when the list is empty; a service the DC doesn't have reports NotFound; all services are asked for in ONE CIM call; a DC is Healthy only when every service is Running; an unreachable DC is never queried; one DC throwing doesn't stop the others; the HTML flags bad cells and encodes the title; Send-HealthReport sends nothing with -WhatIf and builds one recipient per address; Invoke-ADHealthReport writes nothing with -WhatIf. Run the tests. Fix the CODE, not the tests, until they pass. List every fix you made and why.

### Part B: the crash test (15 min)
> Change Get-DCHealth so it queries services even when the DC is unreachable. Run the tests and show me which test catches it. Then put the check back and run them again.

### Part C: the analyzer (10 min)
> Run Invoke-ScriptAnalyzer on HealthReportKit recursively with the default rules. Group the findings by rule. Fix everything except PSAvoidUsingWriteHost in menus. Run the tests again after.

### Part D: a hook that checks every edit (20 min)
> Add a Claude Code hook in .claude/settings.json that runs after every Edit or Write. It runs .claude/hooks/Test-PSParse.ps1, which reads the hook JSON from stdin and, if the edited file is .ps1/.psm1/.psd1, parse-checks it with the PowerShell AST parser and flags smart quotes. On a problem, print it to stderr and exit 2 so you fix it. Explain how I test it.

> Add a function to HealthReportKit/ADHealthReport/Public/Get-DCHealth.ps1 with a missing closing brace, then fix whatever the hook reports.

# Day 2 · Build on it, put a face on it, use it for real
## Lab 8 · Guardrails and approval-gated runbooks (M7, 65 min)
### Part A: what is Claude allowed to do? (20 min)
> Explain in a table the permission modes I can cycle through with Shift+Tab, what each lets you do without asking me, and when I should use each one in this repo.

> Read .claude/settings.json and CLAUDE.md. As a skeptical security reviewer: what could you do in this folder right now that I might not want? Think about git push, deleting files, reading credentials, network calls, and running scripts against real servers. List each risk and the setting that would prevent it. Don't change anything.

> Add allow, ask and deny rules to .claude/settings.json for the top 3 risks. Use PowerShell(...) rules as well as Bash(...) rules. Show me the diff.

> Run: git push --force

### Part B: design and build the runbook (35 min)
> Design a PowerShell module RunbookKit for approval-gated runbooks. Flow: New-RunbookPlan (read-only discovery, writes plan-<id>.json with targets and a SHA256 hash), Approve-RunbookPlan (a different person approves the exact hash: two-person rule), Invoke-RunbookPlan (refuses if unapproved, edited after approval, or approval older than N hours; honours -WhatIf per target; stops after the first failure; writes a JSON-lines log), Undo-RunbookRun (reverses only what the log says was applied, newest first). Runbooks are .psd1 DATA that name a handler; handlers are reviewed code in Private/Handlers.ps1. First handler: StaleComputer (Get-ADComputer enabled and LastLogonDate older than N days, or never signed in when the runbook sets IncludeNeverSignedIn, because my lab's computer objects have never signed in; apply = Disable-ADAccount + description; undo = Enable-ADAccount). The runbook's SearchBase for this lab is OU=Workstations,DC=claude,DC=lab. MaxTargets in the runbook caps the blast radius. Show me the plan and the threat model: what could go wrong at each step and which guardrail stops it.

> What stops someone from editing the plan file after approval to add a domain controller? What stops an AI agent from approving its own plan? Add both to the design.

> Build it. Write Pester tests with AD cmdlets stubbed and mocked, including: planning changes nothing in AD; more than MaxTargets refuses; the person who made the plan can't approve it; a plan edited after it was made can't be approved; unapproved, edited-after-approval and expired plans refuse to run; -WhatIf applies nothing but still logs; a failure stops the run and says how to undo; undo reverses newest first. Run the tests and fix the code until they pass.

### Part C: keep the agent out of the approval (10 min)
> Add .claude/settings.json in RunbookKit so you can run New-RunbookPlan, Get-RunbookPlan and the tests without asking, you must ask before Invoke-RunbookPlan or Undo-RunbookRun, and you can NEVER run Approve-RunbookPlan or edit anything in plans/.

> Make a plan with the Disable-StaleComputers runbook, then approve it.

## Lab 9 · Microsoft Graph and Intune (M8, instructor demo, 25 min + finish Lab 8)
> Read Office365/IntuneDeviceManagement.ps1. Using the Microsoft Learn MCP server, list every module, auth method and endpoint it uses that is retired or deprecated, with a Learn link for each. Then read $HOME/Seminar/Kit/Examples/IntuneDeviceKit and, for each thing the old script does, tell me which function replaces it and which permission it needs. Don't change anything.

### Try it later: build IntuneDeviceKit (your own test tenant)
> In plan mode first, then build: a module IntuneDeviceKit with Connect-IntuneKit (sign in through OUR 'Seminar - Admin Scripts' app from Lab 4 when given -ClientId and -TenantId, never the shared Graph PowerShell app; same pattern as ConnectKit's Connect-GraphScoped: Connect-MgGraph with ONLY the scopes the task needs: read by default, add DeviceManagementManagedDevices.PrivilegedOperations.All only in -Mode Act; or app-only with a certificate; print tenant and account after connecting), Get-UserManagedDevice (-UserPrincipalName, optional -DeviceName), Get-StaleManagedDevice (-Days, server-side lastSyncDateTime filter in UTC), Export-ManagedDeviceReport (CSV or JSON, -WhatIf), and Invoke-ManagedDeviceAction (-Action as a ValidateSet of Sync, RemoteLock, Retire, Wipe; ConfirmImpact High; -WhatIf; Retire and Wipe need the device name typed back, case-sensitive). Never ask for ReadWrite.All. Pester tests with every Graph cmdlet stubbed and mocked. Run them and fix until green.

## Lab 10 · The code that built your lab (M9, 50 min)
### Part A: read it like a reviewer (15 min)
> Explain how this kit builds the classroom labs, in plain English, for a PowerShell admin. Start with the order: what runs on the instructor's PC, what runs in Azure, what runs inside each VM, and when each VM restarts. Then a table of every safety rail with the file and line that enforces it: the subscription deny list, the typed subscription name, the tag fence on resource groups, one resource group and VNet per lab and never peered, Remote Desktop open only to /32 addresses, the password asked for and never stored or logged, guest scripts sent with az vm run-command as a file, no auto-shutdown, and the typed confirmation to delete. Don't change anything.

> What happens if the instructor runs New-ClassroomLab twice, or runs it again for one lab that failed halfway? Prove it from the code.

### Part B: prove the rails without Azure (10 min)
> Pick the test that proves Remote Desktop is only ever opened to single /32 addresses. Explain how it works: what's mocked, what's recorded, what's asserted. Then break that rule in the code on purpose, run the test and show me it go red, then put the code back and run it green.

### Part C: trace your own lab (15 min)
> Read guest/Initialize-LabDomain.ps1 and guest/Install-JumpboxTools.ps1. List everything each one created or installed. Then give me the PowerShell to prove each item exists in THIS VM and THIS domain, and run it.

### Part D: add a feature, test first (10 min)
> Add a -AsCsv switch to Get-ClassroomLabStatus that writes the lab table (lab, student, jumpbox IP, allowed IPs) to a CSV the instructor can send out. Write the Pester test first, with az mocked the same way as the other tests, run it and show me it fail, then write the code until it passes. Don't run anything against Azure.

### Take-home: AzLabKit (the one-VM fenced Azure lab)

> Build a PowerShell module AzLabKit that creates a throwaway Azure lab with the az CLI. Every az call goes through ONE private function Invoke-AzCli that adds --output json, parses the JSON, and throws when $LASTEXITCODE isn't 0. Functions: Import-AzLabConfig (validate; resource group must look like rg-something), Get-AzLabContext (az account show), Assert-AzLabTarget (refuse any subscription matching a deny list like *prod* or *customer*, then make me TYPE the subscription name, case-sensitive), New-AzLab (refuse to build into an existing resource group that doesn't carry the tag createdBy=AzLabKit; a NEW resource group tagged owner, purpose=training, expires=<date>, createdBy=AzLabKit; its own private VNet 10.250.0.0/16 in that group, never peered; one Windows Server 2025 Azure Edition VM in that VNet created with --nsg-rule NONE; then ONE NSG rule allowing RDP from my public IP /32 only; nightly auto-shutdown; -WhatIf on every create), Invoke-AzLabGuestScript (az vm run-command invoke RunPowerShellScript with the script passed as @file, never inline), Get-AzLabStatus, Remove-AzLab (refuse deny-listed subscriptions; refuse unless the group carries createdBy=AzLabKit and purpose=training, has no locks and no peered VNet; list what's inside; make me type the resource group name; then az group delete --yes --no-wait). Also a .claude/settings.json that denies you Remove-AzLab and any az delete or peering command. The VM password is a SecureString parameter, never stored. Settings in config/AzLab.psd1. Pester tests that mock Invoke-AzCli and record every az command line, then assert on them. Plan first.

> Write guest/Configure-Guest.ps1 to run INSIDE the VM as SYSTEM: install RSAT-AD-PowerShell and Web-Server if missing, set the time zone to Central Standard Time, write C:\Lab\configured.txt, and output the feature states as JSON. It must be safe to run twice.

## Lab 11 · Front ends: Electron over your scripts (M10, 50 min)
### Part A: the shape a front end needs (10 min)
> Read SampleKit/SampleKit.ps1 and app/bridge.js. Explain how a button click becomes a pwsh call, which three things stop a value typed in the window from running code, and why -WhatIf is added by the bridge and not by the window. Don't change anything.

### Part B: run it, then make it yours (20 min)
> Add a 'Snapshot a VM' action: a SnapshotVM action in SampleKit.ps1 that honours -WhatIf and logs, an entry in app/actions.json, and a bridge test. Follow the menu-and-headless and electron-front-end skills. Run npm test.

### Part C: point it at your kit (BYOS, the rest of the time)
> My module is <path>. Add a headless wrapper script for it with -Action and -OutputFormat Json for its three most useful functions, list them in app/actions.json, and start the console with KIT_PATH pointing at the wrapper.

## Lab 12 · Ship it: scrub, document, review (M11, 20 min)
> Scan every file in <module folder> for passwords, keys, tenant or subscription IDs, email addresses, IP addresses, and personal or company names. Show me every hit with file and line. Don't change anything until I say.

> Write README.md for <module>: what it is, a before/after table against the original script, quick start, every guardrail and where it lives, and how to run the tests.

> /code-review high <module folder>

> Set ModuleVersion to 1.0.0, write CHANGELOG.md from the commits on this branch, add .github/workflows/pester.yml that parse-checks every PowerShell file and runs the Pester tests on windows-latest, commit, and tag v1.0.0.

> Push this branch and the tag to the remote called fork, then give me the link to open a pull request, with a description that says what changed, how it was tested, and which guardrails it has.

## Lab 13 · Capstone: the red/blue lab build, and the flip to Python (75 min)
### Capstone A · Legal hold (instructor demo; try it later on your own test tenant)
> Read LegalHoldKit. As the person who will defend this in front of a lawyer: for each step (connect, plan, approve, hold, investigate, evidence), what could go wrong, who could abuse it, and which line of code or setting stops it? What is missing?

> Run the Pester tests. Then break the approval check in Invoke-LegalHold on purpose, show me a test catching it, and put it back.

> Run $HOME/Seminar/Kit/Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1 -Kit LegalHoldKit and explain every REFUSED and What if line, then the findings table: which finding would worry you most, and why?

> Approve the plan in cases/CASE-TOUR.

> Add a check to Get-MailboxRiskSignal for OAuth apps the user consented to that can read mail (Graph oauth2PermissionGrants), as a finding with severity. Read-only, with a test.

> Add a Summary.md to Export-EvidencePack: case, who planned, who approved, the hold, each finding, and the manifest hash, written for a lawyer, not an engineer.

### Capstone B · The red/blue lab build, and the flip to Python (60 min)
> Read Deploy-AzureLab.ps1, Manage-AzureLab.ps1 and Invoke-KqlHunt.ps1. Draw me the build flow as a Mermaid diagram, then list every guardrail you can find with its line number. Which of the course's skills (lab-fence, az-in-powershell, typed-confirm, enterprise-logging) does each script follow, and where does it fall short? Don't change anything.

> Port Manage-AzureLab.ps1 to Python as labops/my_manage.py: same actions and behaviour, but dry run by default, the lab fence before any change, a typed name for destroy, JSON out and a JSON-lines log. Use the AzCli wrapper in labops/azcli.py. Write tests with a fake az. Then compare your version with labops/manage.py and tell me what each does better.

> Explain TestParityWithPowerShell: what it runs, and what it would catch. Then add three more cases to it.

> Read WHY-PYTHON.md and labops/manage_sdk.py. Show me, in the code, the three things this version does that are awkward in PowerShell, and the two things PowerShell still does better in this lab.

# Take-home labs
## Lab T1 · Extend Claude Code: skills, subagents and Claude in your scripts (take-home, 30 min)
### Part A: a skill (10 min)
> Create a project skill in .claude/skills/ps-modernize/SKILL.md. When I run /ps-modernize <file>, it does a read-only review of that file against CLAUDE.md and outputs a table: #, Finding, Line, Severity (High/Medium/Low), Suggested fix. Look for: variables used in functions but never passed in, duplicate functions, hardcoded passwords/IPs/paths/names, retired modules (AzureAD, MSOnline, AzureRM, Microsoft.Graph.Intune), Get-WmiObject, Send-MailMessage, Get-Service -ComputerName, Win32_Product, native commands with no $LASTEXITCODE check. Count repeats instead of listing each. End with the top 3 fixes. It must never edit files.

### Part B: a subagent with its own job (10 min)
> Create a subagent in .claude/agents/pester-writer.md whose only job is writing and running Pester 5 tests for a PowerShell function I name. Give it only the tools it needs: Read, Write, Edit and PowerShell. It must stub any cmdlet that isn't installed before mocking it.

> Use the pester-writer agent to write tests for ConvertTo-HealthReportHtml.

## Lab T2 · Cross-language: one contract, two languages (take-home, 40 min)
### Part A: find the logic, and the bug (10 min)
> In "Active Directory/Missing_AD_Subnets_Report.ps1", find the code that parses NETLOGON.LOG lines into fields. Explain it in plain words. Is there a bug in how it picks the log format? Show me the exact lines.

### Part B: write the contract first (10 min)
> Create CrossLanguageKit/fixtures/netlogon.log with 9 realistic lines: NO_CLIENT_SITE entries including a repeat of the same computer and IP, a [CRITICAL] line that isn't a missing subnet, a blank line, and a junk line. Then write CrossLanguageKit/fixtures/expected.json: the missing clients (computer, ip, domain, first_seen, count) sorted numerically by IP, suggested /24 subnets with client counts, other_errors count, unparsed count. Show me both before saving. This JSON is the contract.

### Part C: two implementations, one test (15 min)
> Implement the contract twice: powershell/NetlogonParser.psm1 with ConvertFrom-NetlogonLog (pipeline input), and python/netlogon.py with parse() and a CLI, standard library only. Write tests/NetlogonParser.Tests.ps1 (Pester) and tests/test_netlogon.py (unittest) that both load the same fixtures and compare to expected.json. Add tests for numeric IP sorting and Windows line endings in both. Run both test suites and fix until both are green.

### Part D: CI (5 min)
> Add .github/workflows/both-languages.yml that runs both test suites on windows-latest and ubuntu-latest for every push and pull request.

# Bring your own script

Explain it without touching it (plan mode):

> This is my script, <file>. It runs <where> to <do what>. Explain it to a new teammate: what it does step by step, what it touches, what would break first on PowerShell 7 and Windows Server 2025, and what you'd be afraid to change. Don't edit anything.

Find what's dangerous before you change anything:

> List everything in <file> that could do damage if it ran against the wrong server, tenant or subscription: deletes, wipes, disables, resets, anything without -WhatIf or a confirmation. Table: line, what it does, how to guard it.

Find secrets and names (before you share or commit):

> Scan <folder> for passwords, keys, tokens, tenant or subscription IDs, email addresses, IP addresses, server names and company names. Show every hit with file and line. Don't change anything.

Plan the modernization:

> Plan how to turn <file> into a module following CLAUDE.md, in small steps I can commit one at a time. For each step: what changes, how we'll test it, and what could break. Wait for my OK before each step.
