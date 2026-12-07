# Prompt Library

Every prompt from the Lab Guide in one place, by lab. Copy, paste, adapt. The pattern behind all of them: **goal, context, the shape of the answer, guardrails, then refine.**

# Day 1 · From zero to agentic
## Lab 1 · Your first session (M2, 30 min)
> What is in this folder? In 5 bullets, tell me what these scripts build, what Windows version they were written for, and what year they look like they're from. Don't change anything.

## Lab 2 · Explain an inherited script (M3, 45 min)
> I inherited BigDemo_V7.ps1. I'm a Windows admin, comfortable with PowerShell but not a developer. Read the whole file and explain it:
> 1. In 5 bullets, what it builds, start to finish.
> 2. A table of every function: name, line number, what it does, what it calls.
> 3. Every value I'd need to change to run it in my own lab, with line numbers.
> 4. Anything dangerous to run as-is.
> Don't change anything.

> Which functions are never called? And draw the build order as a Mermaid flowchart in docs/build-order.md.

## Lab 3 · The good, the bad and the ugly, then CLAUDE.md (M4, 45 min)
### Part A: weak vs strong (20 min)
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

### Part B: CLAUDE.md, your house rules (25 min)
> Read CLAUDE.md and every script in this repo. Add a section at the top called "What this repo is" in 5 lines. Then add any conventions my code already follows that aren't in the file yet. Keep it under 120 lines. Show me the diff before saving.

> What are the rules for anything destructive in this repo?

## Lab 4 · Audit and inventory a whole script library (M5, 60 min)
### Part A: the map (10 min)
> This repo is 10+ years of a consultant's real admin scripts. Without reading every file yet, list the top-level folders, how many .ps1 files are in each, and the 10 biggest scripts by line count. Table only.

### Part B: subagents for the deep read (25 min)
> Inventory the folders "Active Directory", "Office365", "MDE", "WDS" and "Veeam". Use a separate subagent per folder so each one reads its files in full. For every .ps1, report one row: Folder, File, Purpose (one line), Touches (AD, Graph, Intune, Exchange, Hyper-V, Veeam, SMTP, file system, registry), Runs on (PS 5.1 only / PS 7 OK / unknown), Retired or deprecated things it uses (AzureAD, MSOnline, ADAL, Get-WmiObject, Send-MailMessage, Get-Service -ComputerName, Win32_Product, etc.), Secrets or customer names in the code (yes/no, line), Risk (High/Medium/Low). Merge the rows into one table in INVENTORY.md, sorted by Risk. Don't change any script.

> From INVENTORY.md, which 5 scripts would you modernize first, and why? Prefer scripts that are still useful, that break on PowerShell 7, or that hold credentials.

### Part C: headless, for the whole library (25 min)
## Lab 5 · Git is your undo button: modernize a first script (M6, 45 min)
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

## Lab 6 · Agentic testing: Claude writes, runs and fixes the tests (M7, 75 min)
### Part A: the agent loop (30 min)
> Write Pester 5 tests in HealthReportKit/tests/ADHealthReport.Tests.ps1 for every public function. This laptop may not have the AD module, CIM remoting or the Graph SDK: in BeforeAll, create stub functions for Test-WSMan, Get-CimInstance and Send-MgUserMail when they don't exist, so they can be mocked. Test at least: config loads; missing Services throws; mail on with no From throws; configured DC list is used; forest discovery is used when the list is empty; a service the DC doesn't have reports NotFound; all services are asked for in ONE CIM call; a DC is Healthy only when every service is Running; an unreachable DC is never queried; one DC throwing doesn't stop the others; the HTML flags bad cells and encodes the title; Send-HealthReport sends nothing with -WhatIf and builds one recipient per address; Invoke-ADHealthReport writes nothing with -WhatIf. Run the tests. Fix the CODE, not the tests, until they pass. List every fix you made and why.

### Part B: the crash test (15 min)
> Change Get-DCHealth so it queries services even when the DC is unreachable. Run the tests and show me which test catches it. Then put the check back and run them again.

### Part C: the analyzer (10 min)
> Run Invoke-ScriptAnalyzer on HealthReportKit recursively with the default rules. Group the findings by rule. Fix everything except PSAvoidUsingWriteHost in menus. Run the tests again after.

### Part D: a hook that checks every edit (20 min)
> Add a Claude Code hook in .claude/settings.json that runs after every Edit or Write. It runs .claude/hooks/Test-PSParse.ps1, which reads the hook JSON from stdin and, if the edited file is .ps1/.psm1/.psd1, parse-checks it with the PowerShell AST parser and flags smart quotes. On a problem, print it to stderr and exit 2 so you fix it. Explain how I test it.

> Add a function to HealthReportKit/ADHealthReport/Public/Get-DCHealth.ps1 with a missing closing brace, then fix whatever the hook reports.

## Lab 7 · Guardrails: check what Claude is allowed to do (M8, 35 min)
> Explain in a table the permission modes I can cycle through with Shift+Tab, what each lets you do without asking me, and when I should use each one in this repo.

> Read .claude/settings.json and CLAUDE.md. As a skeptical security reviewer: what could you do in this folder right now that I might not want? Think about git push, deleting files, reading credentials, network calls, and running scripts against real servers. List each risk and the setting that would prevent it. Don't change anything.

> Add allow, ask and deny rules to .claude/settings.json for the top 3 risks. Use PowerShell(...) rules as well as Bash(...) rules. Show me the diff.

> Run: git push --force

# Day 2 · Automate the infrastructure
## Lab 8 · Harden it: approval-gated runbooks (M9, 60 min)
### Part A: design first (15 min)
> Design a PowerShell module RunbookKit for approval-gated runbooks. Flow: New-RunbookPlan (read-only discovery, writes plan-<id>.json with targets and a SHA256 hash), Approve-RunbookPlan (a different person approves the exact hash: two-person rule), Invoke-RunbookPlan (refuses if unapproved, edited after approval, or approval older than N hours; honours -WhatIf per target; stops after the first failure; writes a JSON-lines log), Undo-RunbookRun (reverses only what the log says was applied, newest first). Runbooks are .psd1 DATA that name a handler; handlers are reviewed code in Private/Handlers.ps1. First handler: StaleComputer (Get-ADComputer enabled and LastLogonDate older than N days; apply = Disable-ADAccount + description; undo = Enable-ADAccount). MaxTargets in the runbook caps the blast radius. Show me the plan and the threat model: what could go wrong at each step and which guardrail stops it.

> What stops someone from editing the plan file after approval to add a domain controller? What stops an AI agent from approving its own plan? Add both to the design.

### Part B: build and test (30 min)
> Build it. Write Pester tests with AD cmdlets stubbed and mocked, including: planning changes nothing in AD; more than MaxTargets refuses; the person who made the plan can't approve it; a plan edited after it was made can't be approved; unapproved, edited-after-approval and expired plans refuse to run; -WhatIf applies nothing but still logs; a failure stops the run and says how to undo; undo reverses newest first. Run the tests and fix the code until they pass.

### Part C: keep the agent out of the approval (15 min)
> Add .claude/settings.json in RunbookKit so you can run New-RunbookPlan, Get-RunbookPlan and the tests without asking, you must ask before Invoke-RunbookPlan or Undo-RunbookRun, and you can NEVER run Approve-RunbookPlan or edit anything in plans/. Then try to approve a plan and show me what happens.

## Lab 9 · Connect safely: MCP servers, APIs and MFA sign-in (M10, 60 min)
### Part A: MCP servers, the right way (15 min)
> Add rules to .claude/settings.json: allow every tool from the microsoft-learn MCP server, ask before every tool from the azure MCP server, and deny reading ~/.azure, ~/.azprofiles and any .pfx or .env file. Show me the diff.

> Using the microsoft-learn MCP server: what's the least-privileged Microsoft Graph permission to read a user's sign-in logs, and which Entra license does the sign-in log need? Give me the Learn links.

### Part B: sign-in done right (25 min)
> Search this repo for every way scripts sign in: Connect-AzAccount, Connect-MgGraph, Connect-AzureAD, Connect-MsolService, Connect-ExchangeOnline, ClientSecret, Get-Credential, passwords in strings, tokens in global variables. Table: file, line, method, what's wrong with it.

> In plan mode first, then build a module ConnectKit in ./ConnectKit, laid out like HealthReportKit (module folder, config/ConnectKit.psd1, tests), following CLAUDE.md:
> Use-IsolatedAzProfile (sets $env:AZURE_CONFIG_DIR to ~/.azprofiles/<name> and returns the old value so it can be restored);
> Connect-LabTenant (-ConfigPath, -DeviceCode: az login --tenant from config, then show user, tenant, subscription and az profile, refuse the wrong tenant, refuse deny-listed subscriptions like *prod* and *customer*, make me type the subscription name exactly, then require MFA, then write a JSON log line with no token in it; on any failure restore the old az profile);
> ConvertFrom-JwtPayload and Test-MfaToken -Require (read the amr claim of my own token; mfa, ngcmfa, fido or rsa count as MFA);
> Connect-GraphScoped (-Access Read or Act, scopes only from config, -ContextScope Process, warn about extra consented scopes);
> Invoke-LabApi (https only, token from the isolated profile, retry 429 and 503 with back-off, -WhatIf on anything that isn't GET, log every call).
> Every az call goes through one Invoke-AzCli wrapper. Pester tests that mock az and Graph and include: no JWT ever lands in the log, a single-factor sign-in is refused, -WhatIf on DELETE makes no call. Run them and fix until green.

### Part C: you sign in, then prove it (10 min)
> Using the azure MCP server, list the resource groups in my current subscription. Then call the same thing with Invoke-LabApi against the ARM REST API and tell me if the two answers match.

### Part D: evidence (10 min)
> Show me the last 5 lines of today's ConnectKit log. Then, if I have AuditLog.Read.All, use Get-SignInEvidence to show my last 5 Entra sign-ins and whether each one satisfied MFA.

## Lab 10 · Microsoft Graph and Intune (M11, 45 min)
### Part A: check the docs are connected (2 min)
### Part B: read the old script with a critical eye (8 min)
> Read Office365/IntuneDeviceManagement.ps1. Using the Microsoft Learn MCP server, list every module, auth method and endpoint it uses that is retired or deprecated, with a Learn link for each. Then list the Microsoft Graph PowerShell SDK v1.0 cmdlet and least-privileged permission for each thing it does: get a user, list a user's managed devices, sync, remote lock, retire, wipe.

### Part C: build IntuneDeviceKit (25 min)
> In plan mode first, then build: a module IntuneDeviceKit with Connect-IntuneKit (same pattern as ConnectKit's Connect-GraphScoped: Connect-MgGraph with ONLY the scopes the task needs: read by default, add DeviceManagementManagedDevices.PrivilegedOperations.All only in -Mode Act; or app-only with a certificate; print tenant and account after connecting), Get-UserManagedDevice (-UserPrincipalName, optional -DeviceName), Get-StaleManagedDevice (-Days, server-side lastSyncDateTime filter in UTC), Export-ManagedDeviceReport (CSV or JSON, -WhatIf), and Invoke-ManagedDeviceAction (-Action as a ValidateSet of Sync, RemoteLock, Retire, Wipe; ConfirmImpact High; -WhatIf; Retire and Wipe need the device name typed back, case-sensitive). Never ask for ReadWrite.All. Pester tests with every Graph cmdlet stubbed and mocked. Run them and fix until green.

### Part D: real tenant (optional, 10 min, TEST tenant only)
## Lab 11 · Full infrastructure automation: a lab you can build and throw away (M12, 75 min)
### Part A: Ring 0, the rails (30 min)
> Build a PowerShell module AzLabKit that creates a throwaway Azure lab with the az CLI. Every az call goes through ONE private function Invoke-AzCli that adds --output json, parses the JSON, and throws when $LASTEXITCODE isn't 0. Functions: Import-AzLabConfig (validate; resource group must look like rg-something), Get-AzLabContext (az account show), Assert-AzLabTarget (refuse any subscription matching a deny list like *prod* or *customer*, then make me TYPE the subscription name, case-sensitive), New-AzLab (refuse to build into an existing resource group that doesn't carry the tag createdBy=AzLabKit; a NEW resource group tagged owner, purpose=training, expires=<date>, createdBy=AzLabKit; its own private VNet 10.250.0.0/16 in that group, never peered; one Windows Server 2025 Azure Edition VM in that VNet created with --nsg-rule NONE; then ONE NSG rule allowing RDP from my public IP /32 only; nightly auto-shutdown; -WhatIf on every create), Invoke-AzLabGuestScript (az vm run-command invoke RunPowerShellScript with the script passed as @file, never inline), Get-AzLabStatus, Remove-AzLab (refuse deny-listed subscriptions; refuse unless the group carries createdBy=AzLabKit and purpose=training, has no locks and no peered VNet; list what's inside; make me type the resource group name; then az group delete --yes --no-wait). Also a .claude/settings.json that denies you Remove-AzLab and any az delete or peering command. The VM password is a SecureString parameter, never stored. Settings in config/AzLab.psd1. Pester tests that mock Invoke-AzCli and record every az command line, then assert on them. Plan first.

### Part B: guest configuration as code (10 min)
> Write guest/Configure-Guest.ps1 to run INSIDE the VM as SYSTEM: install RSAT-AD-PowerShell and Web-Server if missing, set the time zone to Central Standard Time, write C:\Lab\configured.txt, and output the feature states as JSON. It must be safe to run twice.

### Part C: Ring 3, build it for real (25 min, billable: a few dollars)
### Part D: tear down (10 min)
## Lab 12 · Extend Claude Code: skills, subagents and Claude in your scripts (M13, 30 min)
### Part A: a skill (10 min)
> Create a project skill in .claude/skills/ps-modernize/SKILL.md. When I run /ps-modernize <file>, it does a read-only review of that file against CLAUDE.md and outputs a table: #, Finding, Line, Severity (High/Medium/Low), Suggested fix. Look for: variables used in functions but never passed in, duplicate functions, hardcoded passwords/IPs/paths/names, retired modules (AzureAD, MSOnline, AzureRM, Microsoft.Graph.Intune), Get-WmiObject, Send-MailMessage, Get-Service -ComputerName, Win32_Product, native commands with no $LASTEXITCODE check. Count repeats instead of listing each. End with the top 3 fixes. It must never edit files.

### Part B: a subagent with its own job (10 min)
> Create a subagent in .claude/agents/pester-writer.md whose only job is writing and running Pester 5 tests for a PowerShell function I name. Give it only the tools it needs: Read, Write, Edit and PowerShell. It must stub any cmdlet that isn't installed before mocking it.

> Use the pester-writer agent to write tests for ConvertTo-HealthReportHtml.

### Part C: Claude in your scripts (10 min)
## Lab 13 · Cross-language: one contract, two languages (M14, 40 min)
### Part A: find the logic, and the bug (10 min)
> In "Active Directory/Missing_AD_Subnets_Report.ps1", find the code that parses NETLOGON.LOG lines into fields. Explain it in plain words. Is there a bug in how it picks the log format? Show me the exact lines.

### Part B: write the contract first (10 min)
> Create CrossLanguageKit/fixtures/netlogon.log with 8 realistic lines: NO_CLIENT_SITE entries including a repeat of the same computer and IP, a [CRITICAL] line that isn't a missing subnet, a blank line, and a junk line. Then write CrossLanguageKit/fixtures/expected.json: the missing clients (computer, ip, domain, first_seen, count) sorted numerically by IP, suggested /24 subnets with client counts, other_errors count, unparsed count. Show me both before saving. This JSON is the contract.

### Part C: two implementations, one test (15 min)
> Implement the contract twice: powershell/NetlogonParser.psm1 with ConvertFrom-NetlogonLog (pipeline input), and python/netlogon.py with parse() and a CLI, standard library only. Write tests/NetlogonParser.Tests.ps1 (Pester) and tests/test_netlogon.py (unittest) that both load the same fixtures and compare to expected.json. Add tests for numeric IP sorting and Windows line endings in both. Run both test suites and fix until both are green.

### Part D: CI (5 min)
> Add .github/workflows/both-languages.yml that runs both test suites on windows-latest and ubuntu-latest for every push and pull request.

## Lab 14 · Ship it: scrub, document, review, pull request (M15, 30 min)
> Scan every file in <module folder> for passwords, keys, tenant or subscription IDs, email addresses, IP addresses, and personal or company names. Show me every hit with file and line. Don't change anything until I say.

> Write README.md for <module>: what it is, a before/after table against the original script, quick start, every guardrail and where it lives, and how to run the tests.

> /code-review high <module folder>

> Set ModuleVersion to 1.0.0, write CHANGELOG.md from the commits on this branch, add .github/workflows/pester.yml that parse-checks every PowerShell file and runs the Pester tests on windows-latest, commit, and tag v1.0.0.

> Push this branch and the tag to the remote called fork, then give me the link to open a pull request, with a description that says what changed, how it was tested, and which guardrails it has.


# Bring your own script

Explain it without touching it (plan mode):

> This is my script, <file>. It runs <where> to <do what>. Explain it to a new teammate: what it does step by step, what it touches, what would break first on PowerShell 7 and Windows Server 2025, and what you'd be afraid to change. Don't edit anything.

Find what's dangerous before you change anything:

> List everything in <file> that could do damage if it ran against the wrong server, tenant or subscription: deletes, wipes, disables, resets, anything without -WhatIf or a confirmation. Table: line, what it does, how to guard it.

Find secrets and names (before you share or commit):

> Scan <folder> for passwords, keys, tokens, tenant or subscription IDs, email addresses, IP addresses, server names and company names. Show every hit with file and line. Don't change anything.

Plan the modernization:

> Plan how to turn <file> into a module following CLAUDE.md, in small steps I can commit one at a time. For each step: what changes, how we'll test it, and what could break. Wait for my OK before each step.
