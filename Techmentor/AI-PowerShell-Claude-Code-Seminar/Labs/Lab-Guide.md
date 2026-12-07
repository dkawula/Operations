---
title: "AI-Powered PowerShell and Infrastructure Automation with Claude Code"
subtitle: "Lab Guide · 2-day virtual hands-on seminar · December 10–11, 2026 · TechMentor"
---

# How to use this guide

This guide holds every hands-on lab for the two days: 14 labs, a setup lab you do before Day 1, and a capstone. Each one gives you the exact prompt to type, a checkpoint to prove it worked, and a way to catch up if you fall behind.

## The course on one page

| | Day 1 · From zero to agentic | | Day 2 · Automate the infrastructure |
|---|---|---|---|
| 09:00 | M1 Then and now: what PowerShell used to look like | 09:00 | Recap and BYOS check-in |
| 09:30 | M2 Your first Claude subscription, install, sign in · **Lab 1** | 09:15 | M9 Harden it: errors, logging, secrets, approval-gated runbooks · **Lab 8** |
| 10:15 | *Break* | 10:15 | *Break* |
| 10:30 | M3 Anatomy of Claude Code · **Lab 2** | 10:30 | M10 Connect safely: MCP servers, APIs and MFA sign-in · **Lab 9** |
| 11:15 | M4 Prompting like an engineer and CLAUDE.md · **Lab 3** | 11:30 | M11 Microsoft Graph and Intune · **Lab 10** |
| 12:00 | *Lunch* | 12:15 | *Lunch* |
| 12:45 | M5 Audit and inventory a script library · **Lab 4** | 13:00 | M12 Full infrastructure automation and test rings · **Lab 11** |
| 13:45 | M6 Git as your undo button, modernize a first script · **Lab 5** | 14:15 | *Break* |
| 14:30 | *Break* | 14:30 | M13 Extend Claude Code: skills, subagents, Claude in your scripts · **Lab 12** |
| 14:45 | M7 Agentic testing: Claude writes, runs and fixes the tests · **Lab 6** | 15:00 | M14 Cross-language: one contract, two languages · **Lab 13** |
| 16:00 | M8 Guardrails and permissions · **Lab 7** | 15:40 | M15 Governance, team rollout and shipping · **Lab 14** |
| 16:45 | Day 1 wrap and BYOS homework | 16:10 | BYOS capstone: the reveal |
| | | 16:50 | Close |

All times are US Central. Each day runs 9:00 to 5:00 with a 45-minute lunch and two 15-minute breaks.

## How each lab works

Every lab has the same parts:

- **Goal**: what you'll have at the end.
- **Type this**: the exact prompt, in a quote box. Copy it, paste it into Claude Code, press Enter.
- **Checkpoint**: commands that prove you're in the same place as everyone else.
- **Stuck?**: where to copy the finished result from so you can keep going.
- **BYOS** (bring your own script): how to do the lab on a script of your own instead. Every lab has one.

**Claude's words will be different from your neighbour's. The checkpoints won't.** Claude Code writes different text every time, and that's normal. Every lab ends with a checkpoint that checks files, test counts and behaviour, not wording. If your checkpoint passes, you're on track.

**Simulate before you touch anything real.** Every step that changes something (a report, an AD account, an Intune device, an Azure lab, an app registration, a VM) supports `-WhatIf`, which shows what it *would* do and changes nothing. To see all of them at once, run the WhatIf tour. It loads every kit against a fake Azure, Graph, AD and Hyper-V, runs each changing step with `-WhatIf`, and shows each guardrail refusing:

```powershell
./Kit/Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1                  # all kits
./Kit/Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1 -Kit AzLabKit    # one kit
```

`What if:` lines are changes that were not made. `[SIM]` lines are reads against the fake. `REFUSED:` lines are guardrails doing their job.

## Bring your own script (BYOS)

You'll get the most from these two days by working on **your own** scripts, with the instructor helping you. Every lab has a **BYOS** line that tells you how to do it on your code instead of the practice repo. You can switch between the practice repo and your own script at any lab.

- **Before Day 1:** pick 1 to 3 scripts you own and fill in the intake sheet in [BYOS-Guide.md](BYOS-Guide.md). Scrub them first: no passwords, keys, tenant IDs or customer names.
- **During a lab:** type **BYOS** in the chat with your question. The instructor or a co-presenter joins you in a breakout room.
- **At the end:** the capstone is your before and after.

Use your **company's** Claude plan for company code. If your company hasn't approved an AI tool for its code yet, use the practice repo and bring your own *problem* instead of your own file.

## What we practise on

| Repo / kit | Pinned at | Used in |
|---|---|---|
| github.com/dkawula/Hyper-V (`BigDemo_V7.ps1`, a 2016–2019 nested Hyper-V lab builder) | commit `3a87860` | Labs 2, 3 |
| github.com/dkawula/Operations (about 140 real-world admin scripts: AD, Intune, Veeam, S2D, WSUS, Hyper-V) | commit `682693f` | Labs 4, 5, 6, 9, 10, 13 |
| Seminar kit (`Examples\` in your download) | v1.0 | Reference answers for every lab |

The seminar kit's `Examples\` folder holds a finished, tested answer for each build lab:

| Kit | The "after" for | Lab |
|---|---|---|
| `HealthReportKit` | `Active Directory/Weekly-Health-Report.ps1` | 5, 6 |
| `RunbookKit` | An approval-gated runbook: disable stale computer accounts | 8 |
| `ConnectKit` | Every script that signs in: isolated az profile, MFA proof, scoped Graph, logged REST, `.mcp.json` | 9 |
| `IntuneDeviceKit` | `Office365/IntuneDeviceManagement.ps1` | 10 |
| `AzLabKit` | A throwaway Azure lab with safety rails | 11 |
| `CrossLanguageKit` | NETLOGON parsing from `Active Directory/Missing_AD_Subnets_Report.ps1`, in PowerShell and Python | 13 |
| `DemoLabKit`, `AppRegKit`, `Framework-Starter` | Hyper-V lab module, Entra app registrations as code, a project scaffold | Stretch labs |

## Windows or Mac?

Both work. Everything runs in PowerShell 7 (`pwsh`), and every lab's unit tests use mocks, so you don't need a domain, a tenant or Hyper-V to get green. A few steps are Windows-only (Windows Sandbox, the Active Directory module, real CIM remoting); those are marked **Windows** and have a Mac alternative.

All paths in this guide use `$HOME/Seminar`, which works in PowerShell on both. On Windows that's `C:\Users\<you>\Seminar`.

## The prompt pattern (use it for everything)

1. **Goal**: what you want at the end, in one sentence.
2. **Context**: what Claude doesn't know: what the code is for, where it runs, what good looks like, what it must not touch.
3. **The prompt**: goal + context + the shape of the answer + guardrails.
4. **Expected output**: know what good looks like so you can spot a wrong answer.
5. **Refine**: tell it what's wrong and why. Don't start over.

---

# Lab S · Before Day 1: stock the shop (30 to 45 minutes)

**Goal:** a paid Claude plan, Claude Code installed and signed in, PowerShell 7, Git, Pester, and the two practice repos cloned at the pinned commits.

If you already have a paid Claude plan, skip step 1. If you get stuck on any step, come to the room 30 minutes early on Day 1 and we'll fix it together.

## 1. Get a Claude plan that includes Claude Code

Claude Code needs a paid plan: **Pro, Max, Ultra, Team or Enterprise**, or a **Claude Console** (API) account. The Free plan does not include Claude Code.

| Plan | Price (December 2026, USD) | Good for |
|---|---|---|
| Pro | $20/month, or $17/month billed yearly | This seminar and everyday scripting. Start here. |
| Max | $100/month | Daily heavy use: 5× Pro usage |
| Ultra | $200/month | All-day agentic work: no 5-hour limit, 10× Pro weekly |
| Team | $25/seat/month ($20 yearly), Premium seat $125 ($100 yearly) | Your company: central billing, admin controls, 2 to 150 seats |
| Enterprise | Talk to sales | SSO, audit logs, managed settings, data controls |
| Console (API) | Pay per token | Automation and CI where you want a hard budget |

Prices change. Check **claude.com/pricing** for today's numbers.

1. Go to **claude.ai** and sign up with your work or personal email.
2. Choose **Upgrade**, pick **Pro**, and pay.
3. If your company has a Team or Enterprise plan, ask your admin for a seat instead. Use your company plan for company code.

## 2. Install the tools

**Windows**: open **Windows Terminal** (not as admin):

```powershell
winget install --id Microsoft.PowerShell -e
winget install --id Git.Git -e
winget install --id Microsoft.VisualStudioCode -e
winget install --id Microsoft.AzureCLI -e       # Labs 9 and 11
winget install --id OpenJS.NodeJS.LTS -e        # Lab 9: the Azure MCP Server runs on Node
```

**Mac**: open **Terminal**:

```bash
brew install --cask powershell
brew install git
brew install --cask visual-studio-code
brew install azure-cli node                     # Labs 9 and 11
```

Close and reopen the terminal, then start PowerShell 7 with `pwsh`.

## 3. Install Claude Code

**Windows (PowerShell):**

```powershell
irm https://claude.ai/install.ps1 | iex
```

**Mac:**

```bash
curl -fsSL https://claude.ai/install.sh | bash
```

Open a **new** terminal window and check it:

```powershell
claude --version     # prints a version number, e.g. 2.1.3xx (Claude Code)
claude doctor        # read-only health check of the install and settings
```

If `claude` isn't found, the install folder isn't on your PATH yet. Close every terminal window and open a new one. Still stuck: see the "Troubleshoot installation" page at code.claude.com/docs.

**Windows note:** Git for Windows (installed in step 2) gives Claude Code a Bash tool. Claude Code also has a native **PowerShell tool**; it's on by default on Windows. On a Mac it's opt-in, and you'll switch it on in Lab 1.

## 4. Install Pester and the analyzer

```powershell
Install-Module Pester -RequiredVersion 5.6.1 -Scope CurrentUser -Force -SkipPublisherCheck
Install-Module PSScriptAnalyzer -Scope CurrentUser -Force
```

## 5. Clone the practice repos at the pinned commits

```powershell
New-Item -ItemType Directory -Path $HOME/Seminar -Force | Out-Null
Set-Location $HOME/Seminar
git clone https://github.com/dkawula/Hyper-V.git
git -C Hyper-V switch -c workshop 3a87860
git clone https://github.com/dkawula/Operations.git
git -C Operations switch -c workshop 682693f
```

Get the seminar kit (this guide, the prompts and the tested examples) into `$HOME/Seminar/Kit`:

```powershell
git clone https://github.com/dkawula/AI-PowerShell-Claude-Code-Seminar.git Kit
```

No git access? Download the ZIP from that page (Code → Download ZIP) and unzip it so that `$HOME/Seminar/Kit/Examples` exists.

## 6. Sign in

```powershell
Set-Location $HOME/Seminar/Hyper-V
claude
```

Claude Code opens a browser to sign in. Choose **Claude account with subscription** (Pro/Max/Ultra/Team/Enterprise) or **Console** if your company gave you an API account. Back in the terminal, type `/status`.

**Checkpoint**

```powershell
pwsh -v                                               # PowerShell 7.4 or later
claude --version                                      # a version number
git -C $HOME/Seminar/Hyper-V log -1 --format=%h       # 3a87860
git -C $HOME/Seminar/Operations log -1 --format=%h    # 682693f
(Get-Module Pester -ListAvailable | Sort-Object Version -Descending)[0].Version   # 5.6.1
Test-Path $HOME/Seminar/Kit/Examples                  # True
```

In Claude Code, `/status` shows your account and plan.

**Optional, Windows Pro/Enterprise/Education only:** enable Windows Sandbox for the Lab 11 Ring 1 option (admin PowerShell, then restart):

```powershell
Enable-WindowsOptionalFeature -Online -FeatureName Containers-DisposableClientVM -All
```

---

# Day 1 · From zero to agentic

## Lab 1 · Your first session (M2, 30 min)

**Goal:** a working session, your plan's limits understood, and the keys you'll use all day.

**BYOS:** start `claude` in your own scripts folder instead and ask the same questions about it.

1. Start in the Hyper-V repo:

```powershell
Set-Location $HOME/Seminar/Hyper-V
claude
```

2. Try each of these and say out loud what it shows:

| Type | What it does |
|---|---|
| `/status` | Account, plan, model, working folder |
| `/usage` | What you've used this session and against your plan's 5-hour and weekly limits |
| `/model` | Pick the model. Use the default for this course. |
| `/context` | How full Claude's working memory is |
| `/help` | Every command |
| `Shift+Tab` | Cycles the permission mode: manual → accept edits → plan → auto. Watch the status bar. |
| `Esc` | Stop Claude mid-answer |
| `Esc Esc` | Rewind to an earlier point in the conversation |
| `@` + a file name | Point Claude at a file |
| `!` + a command | Run a shell command yourself without leaving Claude |

3. Your first real prompt. Make sure the status bar says **plan mode** (Shift+Tab), then:

> What is in this folder? In 5 bullets, tell me what these scripts build, what Windows version they were written for, and what year they look like they're from. Don't change anything.

4. **Mac only**: turn on the PowerShell tool so Claude runs PowerShell natively. Exit Claude (`/exit`) and run:

```powershell
New-Item -ItemType Directory -Path $HOME/.claude -Force | Out-Null
'{ "env": { "CLAUDE_CODE_USE_POWERSHELL_TOOL": "1" } }' | Set-Content $HOME/.claude/settings.json
```

If you already have a `~/.claude/settings.json`, add the `env` entry to it instead of overwriting.

**Checkpoint:** you can switch to plan mode and back, `/usage` shows your plan, and Claude described the repo as a Hyper-V lab builder for Windows Server 2016.

## Lab 2 · Explain an inherited script (M3, 45 min)

**Goal:** a function map and a build-order diagram of `BigDemo_V7.ps1`, without changing anything.

**BYOS:** run the same plan-mode prompts on the longest script you own.

In plan mode:

> I inherited BigDemo_V7.ps1. I'm a Windows admin, comfortable with PowerShell but not a developer. Read the whole file and explain it:
> 1. In 5 bullets, what it builds, start to finish.
> 2. A table of every function: name, line number, what it does, what it calls.
> 3. Every value I'd need to change to run it in my own lab, with line numbers.
> 4. Anything dangerous to run as-is.
> Don't change anything.

Then:

> Which functions are never called? And draw the build order as a Mermaid flowchart in docs/build-order.md.

Claude will ask to leave plan mode to write the file. Say yes.

Now try the context tools:

1. Type `/context` and look at how much of the window the big file used.
2. Type `/compact keep the function table and the dangerous-values list` and watch the window shrink.
3. Ask: `Which function waits for PowerShell Direct, and on what line?`. It should still know.

**Checkpoint:** `docs/build-order.md` exists and contains `flowchart`. The function table lists about 18 functions, including `Wait-PSDirect` near line 80.

```powershell
Select-String -Path docs/build-order.md -Pattern 'flowchart'
```

## Lab 3 · The good, the bad and the ugly, then CLAUDE.md (M4, 45 min)

**Goal:** a REVIEW.md that triages the repo, and a CLAUDE.md that holds your house rules.

### Part A: weak vs strong (20 min)

First, the **weak prompt**:

> review this code

Read what comes back. Notice how generic it is: you gave it nothing to work with.

Now the **strong prompt**, in plan mode:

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

Push for the real bugs:

> Which of the BAD findings are actual bugs that change behaviour, versus style? Prove each one with the exact line.

Save it:

> Write the final review to REVIEW.md as a checklist grouped GOOD / BAD / UGLY. Commit it with the message "Add initial review".

| Bug Claude should find | Where |
|---|---|
| `"[$(VMName)]"` runs a command instead of reading `$VMName` | BigDemo_V7.ps1, 2 places |
| `Stage-Labfiles` defined twice; the second wins and hardcodes `D:\DCBuild\ExtraLabFiles` | BigDemo_V7.ps1 |
| `New-UnattendFile` ignores `-Organization`/`-Owner` and reads 4 undeclared variables | BigDemo_V7.ps1, near line 502 |

If one is missing, ask about it by name: "Look at New-UnattendFile. Which variables does it read that it was never given?"

### Part B: CLAUDE.md, your house rules (25 min)

```powershell
Copy-Item $HOME/Seminar/Kit/Labs/Starter-CLAUDE.md ./CLAUDE.md
```

> Read CLAUDE.md and every script in this repo. Add a section at the top called "What this repo is" in 5 lines. Then add any conventions my code already follows that aren't in the file yet. Keep it under 120 lines. Show me the diff before saving.

Test that it works. Run `/clear` (fresh conversation, same folder), then:

> What are the rules for anything destructive in this repo?

**Checkpoint:** Claude's answer mentions **typed confirmation** and **-WhatIf** without you saying either word.

```powershell
Select-String -Path REVIEW.md -Pattern 'Stage-Labfiles','VMName','Organization' | Select-Object LineNumber
git add CLAUDE.md; git commit -m "Add CLAUDE.md"
git log --oneline -2       # Add CLAUDE.md, Add initial review
```

**BYOS:** run the strong prompt on your own script. Change the first paragraph to describe it.

## Lab 4 · Audit and inventory a whole script library (M5, 60 min)

**Goal:** an INVENTORY.md for a real library of about 140 scripts: what each one does, what it touches, what's retired, and what to fix first. Built three ways: one prompt, subagents, and headless.

```powershell
Set-Location $HOME/Seminar/Operations
Copy-Item $HOME/Seminar/Kit/Labs/Starter-CLAUDE.md ./CLAUDE.md
claude
```

### Part A: the map (10 min)

> This repo is 10+ years of a consultant's real admin scripts. Without reading every file yet, list the top-level folders, how many .ps1 files are in each, and the 10 biggest scripts by line count. Table only.

### Part B: subagents for the deep read (25 min)

> Inventory the folders "Active Directory", "Office365", "MDE", "WDS" and "Veeam". Use a separate subagent per folder so each one reads its files in full. For every .ps1, report one row: Folder, File, Purpose (one line), Touches (AD, Graph, Intune, Exchange, Hyper-V, Veeam, SMTP, file system, registry), Runs on (PS 5.1 only / PS 7 OK / unknown), Retired or deprecated things it uses (AzureAD, MSOnline, ADAL, Get-WmiObject, Send-MailMessage, Get-Service -ComputerName, Win32_Product, etc.), Secrets or customer names in the code (yes/no, line), Risk (High/Medium/Low). Merge the rows into one table in INVENTORY.md, sorted by Risk. Don't change any script.

While it runs, watch the subagents work in parallel. Then:

> From INVENTORY.md, which 5 scripts would you modernize first, and why? Prefer scripts that are still useful, that break on PowerShell 7, or that hold credentials.

### Part C: headless, for the whole library (25 min)

Exit Claude (`/exit`). Headless mode (`claude -p`) runs one prompt and prints the answer, which is how you put Claude inside a loop, a scheduled task or CI. Give it read-only tools so it can't change anything:

```powershell
$files = Get-ChildItem -Path './Active Directory', './WDS', './MDE' -Filter *.ps1
$rows = foreach ($f in $files) {
    $answer = claude -p "Read the file '$($f.FullName)'. Reply with ONE line of JSON only, no code fence, no prose: {`"file`":`"$($f.Name)`",`"purpose`":`"...`",`"ps7`":true|false,`"retired`":[...],`"risk`":`"High|Medium|Low`"}" `
        --allowedTools "Read" --output-format text
    try   { ($answer -join "`n") -replace '(?s)^```(json)?\s*|\s*```$', '' | ConvertFrom-Json -ErrorAction Stop }
    catch { Write-Warning "$($f.Name): not valid JSON. Claude said: $answer" }
}
$rows | Export-Csv ./inventory-headless.csv -NoTypeInformation
$rows | Format-Table file, ps7, risk
```

Talk about what you just did: the AI is now a function inside your PowerShell, returning objects.

**Checkpoint**

```powershell
Test-Path ./INVENTORY.md                                        # True
Select-String ./INVENTORY.md -Pattern 'Weekly-Health-Report'    # listed
Select-String ./INVENTORY.md -Pattern 'IntuneDeviceManagement'  # listed, flagged AzureAD/ADAL
(Import-Csv ./inventory-headless.csv).Count                     # one row per file you looped over
```

**Stuck?** The `try`/`catch` already strips a stray code fence and skips any file whose answer isn't valid JSON, with a warning. If you see many warnings, add `--model sonnet` and run again. If every file warns "Authentication error" or "not signed in", run `claude` once interactively and sign in. Ask Claude to explain why the JSON broke: it's a good lesson about trusting AI output in a pipeline.

**BYOS:** point Part B at your own scripts folder.

## Lab 5 · Git is your undo button: modernize a first script (M6, 45 min)

**Goal:** `Active Directory/Weekly-Health-Report.ps1` turned into a tested-ready module on a branch, in small commits, with one rewind.

**BYOS:** do this lab on your own script, on its own branch. Same prompts, your file name.

The script emails a weekly DC health report. It uses `Get-Service -ComputerName` (gone in PowerShell 7), pings to decide a DC is up, and sends through an SMTP relay with a password in the code.

1. In `$HOME/Seminar/Operations`, start `claude`, switch to plan mode:

> Plan how to turn "Active Directory/Weekly-Health-Report.ps1" into a PowerShell module called ADHealthReport in a new folder HealthReportKit. Requirements:
> - Folders: ADHealthReport/Public, ADHealthReport/Private, config, tests. One function per file. A .psd1 manifest.
> - Functions: Import-HealthConfig, Get-DomainControllerList (config list, or discover the forest), Test-DCReachable (WinRM, not ping), Get-DCServiceState (one Get-CimInstance Win32_Service query per DC, replacing Get-Service -ComputerName), Get-DCHealth (one object per DC with a Healthy flag), ConvertTo-HealthReportHtml, Send-HealthReport (Microsoft Graph Send-MgUserMail, no SMTP password), Invoke-ADHealthReport (end to end).
> - Every value that was hardcoded goes in config/HealthReport.psd1. No customer names or addresses anywhere.
> - Must run on PowerShell 5.1 and 7.
> - Leave the original script untouched.
> List the steps, files, and the behaviour changes from the original. No code yet.

2. Refine once:

> Add -WhatIf to anything that writes a file or sends mail, and make one unreachable DC not stop the report for the others.

3. Approve and build it in commits:

> Create a branch called feature/health-report. Carry out the plan one step per commit with a clear message. Stop after each commit and show me the diff.

4. After two or three commits, practise undo:

> Undo the last commit but keep the changes in my working folder so I can look at them.

Then press **Esc Esc**, pick an earlier point, and choose to restore the code. Redo the step.

**Checkpoint**

```powershell
git branch --show-current                                 # feature/health-report
git log --oneline workshop..HEAD | Measure-Object         # 4 or more commits
Import-Module ./HealthReportKit/ADHealthReport/ADHealthReport.psd1 -Force
(Get-Command -Module ADHealthReport).Count                # 8
Invoke-ADHealthReport -ConfigPath ./HealthReportKit/config/HealthReport.psd1 -WhatIf
```

On a laptop that isn't domain joined, the last command fails at forest discovery. That's expected: put `DomainControllers = @('dc01')` in the config and run it again. It reports `dc01` as not reachable and writes nothing.

**Stuck?** Copy `$HOME/Seminar/Kit/Examples/HealthReportKit` into the repo and commit it.

---

## Lab 6 · Agentic testing: Claude writes, runs and fixes the tests (M7, 75 min)

**Goal:** green Pester tests that run on any laptop with no domain, a crash test that proves they catch a real bug, a clean analyzer run, and a hook that parse-checks every file Claude edits.

**BYOS:** have Claude write tests for the module you built from your own script in Lab 5. Mock everything that touches a server.

### Part A: the agent loop (30 min)

> Write Pester 5 tests in HealthReportKit/tests/ADHealthReport.Tests.ps1 for every public function. This laptop may not have the AD module, CIM remoting or the Graph SDK: in BeforeAll, create stub functions for Test-WSMan, Get-CimInstance and Send-MgUserMail when they don't exist, so they can be mocked. Test at least: config loads; missing Services throws; mail on with no From throws; configured DC list is used; forest discovery is used when the list is empty; a service the DC doesn't have reports NotFound; all services are asked for in ONE CIM call; a DC is Healthy only when every service is Running; an unreachable DC is never queried; one DC throwing doesn't stop the others; the HTML flags bad cells and encodes the title; Send-HealthReport sends nothing with -WhatIf and builds one recipient per address; Invoke-ADHealthReport writes nothing with -WhatIf. Run the tests. Fix the CODE, not the tests, until they pass. List every fix you made and why.

Watch the loop: write → run → read the failure → fix → run again. You didn't run anything yourself.

### Part B: the crash test (15 min)

> Change Get-DCHealth so it queries services even when the DC is unreachable. Run the tests and show me which test catches it. Then put the check back and run them again.

A test you've never seen fail is a test you can't trust. This is how you know they work.

### Part C: the analyzer (10 min)

> Run Invoke-ScriptAnalyzer on HealthReportKit recursively with the default rules. Group the findings by rule. Fix everything except PSAvoidUsingWriteHost in menus. Run the tests again after.

### Part D: a hook that checks every edit (20 min)

> Add a Claude Code hook in .claude/settings.json that runs after every Edit or Write. It runs .claude/hooks/Test-PSParse.ps1, which reads the hook JSON from stdin and, if the edited file is .ps1/.psm1/.psd1, parse-checks it with the PowerShell AST parser and flags smart quotes. On a problem, print it to stderr and exit 2 so you fix it. Explain how I test it.

Break something on purpose:

> Add a function to HealthReportKit/ADHealthReport/Public/Get-DCHealth.ps1 with a missing closing brace, then fix whatever the hook reports.

**Checkpoint**

```powershell
Invoke-Pester ./HealthReportKit/tests -Output Detailed
# Tests Passed: 14, Failed: 0   (yours may have more, never fewer)
Invoke-ScriptAnalyzer -Path ./HealthReportKit -Recurse -Severity Error   # nothing
git add -A; git commit -m "Add tests, analyzer fixes and parse hook"
```

You saw the hook's `PARSE` message appear and Claude fix it on its own.

**Stuck?** Copy `Kit/Examples/HealthReportKit/tests` and `Kit/Examples/DemoLabKit/.claude/hooks`.

## Lab 7 · Guardrails: check what Claude is allowed to do (M8, 35 min)

**Goal:** know what Claude could do in your folder that you don't want, and block it with rules you can read.

**BYOS:** run the red-team prompt in your own repo, against your own CLAUDE.md and settings.

1. Look at the modes you've been using. Press Shift+Tab through them and read the status bar. Then:

> Explain in a table the permission modes I can cycle through with Shift+Tab, what each lets you do without asking me, and when I should use each one in this repo.

2. Be your own red team:

> Read .claude/settings.json and CLAUDE.md. As a skeptical security reviewer: what could you do in this folder right now that I might not want? Think about git push, deleting files, reading credentials, network calls, and running scripts against real servers. List each risk and the setting that would prevent it. Don't change anything.

3. Fix the top three:

> Add allow, ask and deny rules to .claude/settings.json for the top 3 risks. Use PowerShell(...) rules as well as Bash(...) rules. Show me the diff.

4. Prove it:

> Run: git push --force

Claude should refuse and tell you a deny rule blocked it.

**Gotcha worth knowing (Windows):** if you add a `Bash(...)` deny rule and no `PowerShell(...)` rule, Claude Code turns the PowerShell tool **off** for the session, because a Bash rule can't restrict PowerShell. Always add the matching `PowerShell(...)` rule.

**Checkpoint:** `.claude/settings.json` has a `permissions.deny` list with at least one `PowerShell(` rule. Type `/permissions` in Claude and see your rules listed.

**Homework (optional):** run Labs 3 and 5 on a script of your own tonight.

---

# Day 2 · Automate the infrastructure

## Lab 8 · Harden it: approval-gated runbooks (M9, 60 min)

**Goal:** a runbook that disables stale computer accounts, where the AI can plan, only a different human can approve, and nothing runs that wasn't approved exactly as planned.

"The AI proposes, a human approves, the machine executes, the log remembers."

```powershell
Set-Location $HOME/Seminar/Operations
git switch -c feature/runbook
claude
```

### Part A: design first (15 min)

In plan mode:

> Design a PowerShell module RunbookKit for approval-gated runbooks. Flow: New-RunbookPlan (read-only discovery, writes plan-<id>.json with targets and a SHA256 hash), Approve-RunbookPlan (a different person approves the exact hash: two-person rule), Invoke-RunbookPlan (refuses if unapproved, edited after approval, or approval older than N hours; honours -WhatIf per target; stops after the first failure; writes a JSON-lines log), Undo-RunbookRun (reverses only what the log says was applied, newest first). Runbooks are .psd1 DATA that name a handler; handlers are reviewed code in Private/Handlers.ps1. First handler: StaleComputer (Get-ADComputer enabled and LastLogonDate older than N days; apply = Disable-ADAccount + description; undo = Enable-ADAccount). MaxTargets in the runbook caps the blast radius. Show me the plan and the threat model: what could go wrong at each step and which guardrail stops it.

Refine:

> What stops someone from editing the plan file after approval to add a domain controller? What stops an AI agent from approving its own plan? Add both to the design.

### Part B: build and test (30 min)

> Build it. Write Pester tests with AD cmdlets stubbed and mocked, including: planning changes nothing in AD; more than MaxTargets refuses; the person who made the plan can't approve it; a plan edited after it was made can't be approved; unapproved, edited-after-approval and expired plans refuse to run; -WhatIf applies nothing but still logs; a failure stops the run and says how to undo; undo reverses newest first. Run the tests and fix the code until they pass.

### Part C: keep the agent out of the approval (15 min)

> Add .claude/settings.json in RunbookKit so you can run New-RunbookPlan, Get-RunbookPlan and the tests without asking, you must ask before Invoke-RunbookPlan or Undo-RunbookRun, and you can NEVER run Approve-RunbookPlan or edit anything in plans/. Then try to approve a plan and show me what happens.

**Checkpoint**

```powershell
Invoke-Pester ./RunbookKit/tests -Output Detailed      # green, 14 or more
Select-String ./RunbookKit/.claude/settings.json -Pattern 'Approve-RunbookPlan'   # in deny
```

Claude was refused when it tried to approve.

**Stuck?** Copy `Kit/Examples/RunbookKit`.

**BYOS:** write a handler for a task you do by hand today: reset stale service account passwords, clean up old DNS records, disable departed users.

## Lab 9 · Connect safely: MCP servers, APIs and MFA sign-in (M10, 60 min)

**Goal:** Claude Code connected to the Microsoft Learn docs and a **read-only** Azure MCP Server, and a sign-in module you'd trust with a customer tenant: its own az profile, MFA sign-in by browser or device code, the context on screen, a typed subscription name, proof from the token that MFA happened, least-privilege Graph, and a log that holds no secrets.

**BYOS:** bring a script of yours that signs in somewhere (`Connect-AzAccount`, `Connect-MgGraph`, `Connect-ExchangeOnline`, a REST call with a key). In Part B, point the review at it and swap its sign-in for `Connect-LabTenant`.

**You need:** a **test** or lab tenant you can sign in to with MFA, the Azure CLI, and Node.js LTS for the Azure MCP Server (`winget install OpenJS.NodeJS.LTS` or `brew install node`). No tenant? Every part except the live sign-in works with the kit's tests, which mock Azure and Graph.

### Part A: MCP servers, the right way (15 min)

MCP (Model Context Protocol) servers give Claude new tools: docs, Azure, GitHub, a ticketing system. Each one is code that runs with **your** identity, so add them on purpose, scope them, and say which calls need your OK.

```powershell
Set-Location $HOME/Seminar/Operations
git switch -c feature/connect
# Docs: free, no sign-in, shared with the team in .mcp.json
claude mcp add --transport http --scope project microsoft-learn https://learn.microsoft.com/api/mcp
# Azure: read-only, two namespaces only, uses YOUR az login (Windows needs the cmd /c wrapper)
claude mcp add --scope project azure -- cmd /c npx -y @azure/mcp@latest server start --read-only --namespace group --namespace storage
# Mac: claude mcp add --scope project azure -- npx -y @azure/mcp@latest server start --read-only --namespace group --namespace storage
Get-Content ./.mcp.json
```

Start `claude`. It asks you to approve the two project servers. Type `/mcp` and see both connected. Then:

> Add rules to .claude/settings.json: allow every tool from the microsoft-learn MCP server, ask before every tool from the azure MCP server, and deny reading ~/.azure, ~/.azprofiles and any .pfx or .env file. Show me the diff.

> Using the microsoft-learn MCP server: what's the least-privileged Microsoft Graph permission to read a user's sign-in logs, and which Entra license does the sign-in log need? Give me the Learn links.

**Why read-only and why two namespaces?** The Azure MCP Server can do anything your account can. `--read-only` removes the write tools, and `--namespace` exposes only the services you name. Fewer tools means fewer surprises and less context used.

### Part B: sign-in done right (25 min)

First, look at how sign-in usually happens in inherited scripts:

> Search this repo for every way scripts sign in: Connect-AzAccount, Connect-MgGraph, Connect-AzureAD, Connect-MsolService, Connect-ExchangeOnline, ClientSecret, Get-Credential, passwords in strings, tokens in global variables. Table: file, line, method, what's wrong with it.

Then build the pattern the instructor uses in every one of his lab kits:

> In plan mode first, then build a module ConnectKit in ./ConnectKit, laid out like HealthReportKit (module folder, config/ConnectKit.psd1, tests), following CLAUDE.md:
> Use-IsolatedAzProfile (sets $env:AZURE_CONFIG_DIR to ~/.azprofiles/<name> and returns the old value so it can be restored);
> Connect-LabTenant (-ConfigPath, -DeviceCode: az login --tenant from config, then show user, tenant, subscription and az profile, refuse the wrong tenant, refuse deny-listed subscriptions like *prod* and *customer*, make me type the subscription name exactly, then require MFA, then write a JSON log line with no token in it; on any failure restore the old az profile);
> ConvertFrom-JwtPayload and Test-MfaToken -Require (read the amr claim of my own token; mfa, ngcmfa, fido or rsa count as MFA);
> Connect-GraphScoped (-Access Read or Act, scopes only from config, -ContextScope Process, warn about extra consented scopes);
> Invoke-LabApi (https only, token from the isolated profile, retry 429 and 503 with back-off, -WhatIf on anything that isn't GET, log every call).
> Every az call goes through one Invoke-AzCli wrapper. Pester tests that mock az and Graph and include: no JWT ever lands in the log, a single-factor sign-in is refused, -WhatIf on DELETE makes no call. Run them and fix until green.

### Part C: you sign in, then prove it (10 min)

**You** sign in, not Claude. Open a second PowerShell window:

```powershell
Set-Location $HOME/Seminar/Operations
Import-Module ./ConnectKit/ConnectKit/ConnectKit.psd1
Connect-LabTenant -ConfigPath ./ConnectKit/config/ConnectKit.psd1 -DeviceCode     # code + MFA on your phone
Test-MfaToken | Format-List User, TenantId, AuthMethods, IsMfa, Expires
claude        # start Claude from THIS window: its az calls and the Azure MCP Server use the isolated profile
```

Back in Claude:

> Using the azure MCP server, list the resource groups in my current subscription. Then call the same thing with Invoke-LabApi against the ARM REST API and tell me if the two answers match.

Claude should ask before the Azure MCP call (your **ask** rule) and use the isolated profile.

### Part D: evidence (10 min)

> Show me the last 5 lines of today's ConnectKit log. Then, if I have AuditLog.Read.All, use Get-SignInEvidence to show my last 5 Entra sign-ins and whether each one satisfied MFA.

**Checkpoint**

```powershell
Invoke-Pester ./ConnectKit/tests -Output Detailed            # green, 20 or more
Get-Content ./.mcp.json | Select-String 'read-only'          # the Azure server is read-only
Get-ChildItem ./ConnectKit/ConnectKit -Recurse -Include *.ps1,*.psm1,*.psd1 | Select-String -Pattern 'eyJ|ClientSecret|password\s*='   # nothing in the module
claude mcp list                                              # microsoft-learn and azure, both connected
```

**Stuck?** Copy `Kit/Examples/ConnectKit` (it includes a ready `.mcp.json.sample`, `.claude/settings.json` and `CLAUDE.md`).

**Stretch:** app-only automation without secrets. Open `Kit/Examples/AppRegKit/README.md` and ask Claude to add a certificate-based app registration for a scheduled job, then `Connect-MgGraph -ClientId ... -CertificateThumbprint ...`. Or a managed identity: `Connect-MgGraph -Identity` from an Azure VM or Automation account.

## Lab 10 · Microsoft Graph and Intune (M11, 45 min)

**Goal:** `Office365/IntuneDeviceManagement.ps1` (AzureAD module, ADAL token in a global variable, raw `/beta` REST calls, a hardcoded device name, and wipe chosen by commenting lines in and out) rebuilt on the Microsoft Graph PowerShell SDK with least privilege and typed confirmations.

You don't need a tenant for the main lab: the tests mock Graph. If you have a **test** tenant with Intune, Part D lets you run it for real.

**BYOS:** any script of yours that uses AzureAD, MSOnline or raw Graph REST calls: run Part B on it, then Part C's prompt with your script's name.

### Part A: check the docs are connected (2 min)

You added the Microsoft Learn MCP server in Lab 9. Type `/mcp` and check `microsoft-learn` is connected. Skipped Lab 9? Run:

```powershell
claude mcp add --transport http --scope project microsoft-learn https://learn.microsoft.com/api/mcp
```

### Part B: read the old script with a critical eye (8 min)

> Read Office365/IntuneDeviceManagement.ps1. Using the Microsoft Learn MCP server, list every module, auth method and endpoint it uses that is retired or deprecated, with a Learn link for each. Then list the Microsoft Graph PowerShell SDK v1.0 cmdlet and least-privileged permission for each thing it does: get a user, list a user's managed devices, sync, remote lock, retire, wipe.

### Part C: build IntuneDeviceKit (25 min)

> In plan mode first, then build: a module IntuneDeviceKit with Connect-IntuneKit (same pattern as ConnectKit's Connect-GraphScoped: Connect-MgGraph with ONLY the scopes the task needs: read by default, add DeviceManagementManagedDevices.PrivilegedOperations.All only in -Mode Act; or app-only with a certificate; print tenant and account after connecting), Get-UserManagedDevice (-UserPrincipalName, optional -DeviceName), Get-StaleManagedDevice (-Days, server-side lastSyncDateTime filter in UTC), Export-ManagedDeviceReport (CSV or JSON, -WhatIf), and Invoke-ManagedDeviceAction (-Action as a ValidateSet of Sync, RemoteLock, Retire, Wipe; ConfirmImpact High; -WhatIf; Retire and Wipe need the device name typed back, case-sensitive). Never ask for ReadWrite.All. Pester tests with every Graph cmdlet stubbed and mocked. Run them and fix until green.

### Part D: real tenant (optional, 10 min, TEST tenant only)

```powershell
Install-Module Microsoft.Graph.Authentication, Microsoft.Graph.Users, Microsoft.Graph.DeviceManagement, Microsoft.Graph.DeviceManagement.Actions -Scope CurrentUser
Import-Module ./IntuneDeviceKit/IntuneDeviceKit/IntuneDeviceKit.psd1 -Force
Connect-IntuneKit
Get-StaleManagedDevice -Days 30 | Export-ManagedDeviceReport -Path ./stale.csv
Connect-IntuneKit -Mode Act
Get-UserManagedDevice -UserPrincipalName <you@yourtesttenant> | Invoke-ManagedDeviceAction -Action Sync -WhatIf
```

**Checkpoint**

```powershell
Invoke-Pester ./IntuneDeviceKit/tests -Output Detailed      # green, 14 or more
Get-ChildItem ./IntuneDeviceKit/IntuneDeviceKit -Recurse -Include *.ps1,*.psm1 | Select-String -Pattern 'AcquireToken|global:authToken|Connect-AzureAD|ReadWrite\.All'   # nothing in the module
```

**Stuck?** Copy `Kit/Examples/IntuneDeviceKit`.

**Stretch:** Entra app registrations as code with certificates, never secrets: open `Kit/Examples/AppRegKit/README.md` and ask Claude to walk you through it.

## Lab 11 · Full infrastructure automation: a lab you can build and throw away (M12, 75 min)

**Goal:** build a real Azure lab from PowerShell with safety rails on every step, configure the VM from the inside without RDP, check it, and tear it down. Plus the test-ring idea that makes infrastructure code safe to change.

**BYOS:** bring your own build script (Hyper-V, Azure, VMware). Ask Claude which ring each part can be tested in, then write Ring 0 tests for its safety rails.

This is a small, teachable cut of the pattern behind the instructor's full red/blue cyber range: one PowerShell menu that builds a domain, servers and security tooling in Azure using only `az` and `az vm run-command`.

| Ring | Where it runs | What it proves |
|---|---|---|
| 0 | Pester with mocks, any laptop | The logic and the guardrails |
| 1 | Windows Sandbox (Windows Pro/Enterprise) | The script works on a clean Windows box |
| 2 | Hyper-V VM + checkpoint | It works against real roles, and you can roll back |
| 3 | Throwaway Azure resource group | It works in the cloud, then it's deleted |

**You need for Ring 3:** an Azure subscription you are allowed to spend a few dollars in (a Visual Studio, sponsorship or pay-as-you-go **lab** subscription), and the Azure CLI (`winget install Microsoft.AzureCLI` or `brew install azure-cli`). No Azure? Do Parts A and B, then simulate Part C: `./Kit/Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1 -Kit AzLabKit` shows the whole build and teardown with `-WhatIf` against a fake Azure.

**The fence.** Everything this lab does in Azure stays inside its own new resource group (`rg-seminar-lab`) and its own private VNet (`10.250.0.0/16`), never peered to anything. The kit refuses to build into, or delete, a resource group it didn't create, and Claude's settings deny it any delete at all: you run the teardown.

### Part A: Ring 0, the rails (30 min)

```powershell
Set-Location $HOME/Seminar
New-Item -ItemType Directory AzLab | Set-Location
git init
Copy-Item $HOME/Seminar/Kit/Labs/Starter-CLAUDE.md ./CLAUDE.md
claude
```

> Build a PowerShell module AzLabKit that creates a throwaway Azure lab with the az CLI. Every az call goes through ONE private function Invoke-AzCli that adds --output json, parses the JSON, and throws when $LASTEXITCODE isn't 0. Functions: Import-AzLabConfig (validate; resource group must look like rg-something), Get-AzLabContext (az account show), Assert-AzLabTarget (refuse any subscription matching a deny list like *prod* or *customer*, then make me TYPE the subscription name, case-sensitive), New-AzLab (refuse to build into an existing resource group that doesn't carry the tag createdBy=AzLabKit; a NEW resource group tagged owner, purpose=training, expires=<date>, createdBy=AzLabKit; its own private VNet 10.250.0.0/16 in that group, never peered; one Windows Server 2025 Azure Edition VM in that VNet created with --nsg-rule NONE; then ONE NSG rule allowing RDP from my public IP /32 only; nightly auto-shutdown; -WhatIf on every create), Invoke-AzLabGuestScript (az vm run-command invoke RunPowerShellScript with the script passed as @file, never inline), Get-AzLabStatus, Remove-AzLab (refuse deny-listed subscriptions; refuse unless the group carries createdBy=AzLabKit and purpose=training, has no locks and no peered VNet; list what's inside; make me type the resource group name; then az group delete --yes --no-wait). Also a .claude/settings.json that denies you Remove-AzLab and any az delete or peering command. The VM password is a SecureString parameter, never stored. Settings in config/AzLab.psd1. Pester tests that mock Invoke-AzCli and record every az command line, then assert on them. Plan first.

When the tests are green, read the test names out loud. Each one is a rail.

### Part B: guest configuration as code (10 min)

> Write guest/Configure-Guest.ps1 to run INSIDE the VM as SYSTEM: install RSAT-AD-PowerShell and Web-Server if missing, set the time zone to Central Standard Time, write C:\Lab\configured.txt, and output the feature states as JSON. It must be safe to run twice.

### Part C: Ring 3, build it for real (25 min, billable: a few dollars)

```powershell
az login
az account list --output table
az account set --subscription "<your LAB subscription name>"
Import-Module ./AzLabKit/AzLabKit.psd1 -Force
New-AzLab -ConfigPath ./config/AzLab.psd1 -AdminPassword (Read-Host -AsSecureString 'VM admin password') -WhatIf
New-AzLab -ConfigPath ./config/AzLab.psd1 -AdminPassword (Read-Host -AsSecureString 'VM admin password')
Invoke-AzLabGuestScript -ConfigPath ./config/AzLab.psd1 -ScriptPath ./guest/Configure-Guest.ps1
Invoke-AzLabGuestScript -ConfigPath ./config/AzLab.psd1 -ScriptPath ./guest/Configure-Guest.ps1   # second run: no changes
Get-AzLabStatus -ConfigPath ./config/AzLab.psd1
```

Try to build into a subscription whose name contains `prod` and watch it refuse.

### Part D: tear down (10 min)

```powershell
Remove-AzLab -ConfigPath ./config/AzLab.psd1
Get-AzLabStatus -ConfigPath ./config/AzLab.psd1     # Exists: False (after a few minutes)
```

**Checkpoint**

```powershell
Invoke-Pester ./tests -Output Detailed                       # green, 14 or more
az group exists --name rg-seminar-lab                        # false, once the delete finishes
```

**Stuck?** Copy the *contents* of the kit into this folder, so the paths above match: `Copy-Item $HOME/Seminar/Kit/Examples/AzLabKit/* . -Recurse -Force`.

**Ring 1 option (Windows Pro/Enterprise, instead of Part C):** follow `Kit/Examples/DemoLabKit/README.md`: `tests/Save-TestDependencies.ps1`, then `tests/Test-InSandbox.ps1`. It runs real integration tests in a disposable Windows Sandbox with networking off and throws the sandbox away.

## Lab 12 · Extend Claude Code: skills, subagents and Claude in your scripts (M13, 30 min)

**Goal:** a reusable `/ps-modernize` skill, a custom subagent, and Claude running inside a script.

**BYOS:** run `/ps-modernize` on three of your own scripts.

### Part A: a skill (10 min)

> Create a project skill in .claude/skills/ps-modernize/SKILL.md. When I run /ps-modernize <file>, it does a read-only review of that file against CLAUDE.md and outputs a table: #, Finding, Line, Severity (High/Medium/Low), Suggested fix. Look for: variables used in functions but never passed in, duplicate functions, hardcoded passwords/IPs/paths/names, retired modules (AzureAD, MSOnline, AzureRM, Microsoft.Graph.Intune), Get-WmiObject, Send-MailMessage, Get-Service -ComputerName, Win32_Product, native commands with no $LASTEXITCODE check. Count repeats instead of listing each. End with the top 3 fixes. It must never edit files.

Try it on three scripts:

```
/ps-modernize "MDE/MDE_DUO_Daily_Compliance_Report.ps1"
/ps-modernize "WDS/WDS_Weekly_Status.ps1"
/ps-modernize "Hyper-V/BaseImageBuilder.ps1"
```

### Part B: a subagent with its own job (10 min)

> Create a subagent in .claude/agents/pester-writer.md whose only job is writing and running Pester 5 tests for a PowerShell function I name. Give it only the tools it needs: Read, Write, Edit and PowerShell. It must stub any cmdlet that isn't installed before mocking it.

Use it:

> Use the pester-writer agent to write tests for ConvertTo-HealthReportHtml.

Type `/agents` to see it listed.

### Part C: Claude in your scripts (10 min)

Exit Claude. Write a tiny wrapper that turns any script into a review:

```powershell
function Invoke-ClaudeReview {
    param([Parameter(Mandatory, ValueFromPipeline)][System.IO.FileInfo]$File)
    process {
        claude -p "/ps-modernize '$($File.FullName)'" --allowedTools "Read" --output-format text |
            Set-Content -Path "$($File.DirectoryName)/$($File.BaseName).review.md"
    }
}
Get-ChildItem ./WDS -Filter *.ps1 | Invoke-ClaudeReview
```

**Checkpoint**

```powershell
Test-Path ./.claude/skills/ps-modernize/SKILL.md, ./.claude/agents/pester-writer.md   # True True
Get-ChildItem ./WDS -Filter *.review.md                                               # one per script
```

## Lab 13 · Cross-language: one contract, two languages (M14, 40 min)

**Goal:** the NETLOGON "missing subnet" parser from `Active Directory/Missing_AD_Subnets_Report.ps1` rebuilt in PowerShell **and** Python, both tested against the same golden file, with CI on Windows and Linux.

**BYOS:** any parsing logic you own (logs, CSV exports, event XML): write the golden file first, then the second language.

Why this matters: your automation estate is never one language. Claude reads and writes PowerShell, Python, Bash, C#, TypeScript, KQL, YAML and JSON equally well, so the skill to learn is the **contract**, not the syntax.

```powershell
Set-Location $HOME/Seminar/Operations
git switch -c feature/cross-language
claude
```

### Part A: find the logic, and the bug (10 min)

> In "Active Directory/Missing_AD_Subnets_Report.ps1", find the code that parses NETLOGON.LOG lines into fields. Explain it in plain words. Is there a bug in how it picks the log format? Show me the exact lines.

(Claude should notice that it detects the 2012 vs older format, then a few lines later parses everything again with the 2012 headers, throwing its own choice away.)

### Part B: write the contract first (10 min)

> Create CrossLanguageKit/fixtures/netlogon.log with 8 realistic lines: NO_CLIENT_SITE entries including a repeat of the same computer and IP, a [CRITICAL] line that isn't a missing subnet, a blank line, and a junk line. Then write CrossLanguageKit/fixtures/expected.json: the missing clients (computer, ip, domain, first_seen, count) sorted numerically by IP, suggested /24 subnets with client counts, other_errors count, unparsed count. Show me both before saving. This JSON is the contract.

### Part C: two implementations, one test (15 min)

> Implement the contract twice: powershell/NetlogonParser.psm1 with ConvertFrom-NetlogonLog (pipeline input), and python/netlogon.py with parse() and a CLI, standard library only. Write tests/NetlogonParser.Tests.ps1 (Pester) and tests/test_netlogon.py (unittest) that both load the same fixtures and compare to expected.json. Add tests for numeric IP sorting and Windows line endings in both. Run both test suites and fix until both are green.

### Part D: CI (5 min)

> Add .github/workflows/both-languages.yml that runs both test suites on windows-latest and ubuntu-latest for every push and pull request.

**Checkpoint**

```powershell
Invoke-Pester ./CrossLanguageKit/tests/NetlogonParser.Tests.ps1     # green
python -m unittest discover -s CrossLanguageKit/tests -p "test_*.py" -v   # OK  (Mac: python3)
python ./CrossLanguageKit/python/netlogon.py ./CrossLanguageKit/fixtures/netlogon.log
```

No Python? `winget install Python.Python.3.12` or `brew install python`. Or skip Python and ask for the second implementation in C# instead (compiled with `Add-Type`), tested from Pester.

**Stuck?** Copy `Kit/Examples/CrossLanguageKit`.

**Stretch:** "Write a KQL query for Microsoft Sentinel that finds the same NO_CLIENT_SITE events if the NETLOGON log is shipped as a custom table." Or: "Put a small Electron or web front end on ADHealthReport that runs Invoke-ADHealthReport and shows the HTML" (the instructor's S2D Lab app is built exactly this way: an Electron UI over a PowerShell module).

## Lab 14 · Ship it: scrub, document, review, pull request (M15, 30 min)

**Goal:** one of your modules ready for a teammate: scrubbed, documented, reviewed and in a pull request.

**BYOS:** ship the module you built from your own script.

Pick your best module from today (HealthReportKit, RunbookKit, ConnectKit, IntuneDeviceKit or AzLabKit), or, better, **the module you built from your own script**.

1. Scrub:

> Scan every file in <module folder> for passwords, keys, tenant or subscription IDs, email addresses, IP addresses, and personal or company names. Show me every hit with file and line. Don't change anything until I say.

2. Document:

> Write README.md for <module>: what it is, a before/after table against the original script, quick start, every guardrail and where it lives, and how to run the tests.

3. Review with fresh eyes:

> /code-review high <module folder>

4. Changelog and CI:

> Set ModuleVersion to 1.0.0, write CHANGELOG.md from the commits on this branch, add .github/workflows/pester.yml that parse-checks every PowerShell file and runs the Pester tests on windows-latest, commit, and tag v1.0.0.

5. Pull request on your fork (if you have a GitHub account). Fork dkawula/Operations on github.com, then:

```powershell
git remote add fork https://github.com/<your-username>/Operations.git
```

> Push this branch and the tag to the remote called fork, then give me the link to open a pull request, with a description that says what changed, how it was tested, and which guardrails it has.

**Checkpoint:** README.md and CHANGELOG.md exist, `git tag` shows v1.0.0, and your fork shows the branch.

---

# BYOS capstone · The reveal (Day 2, 16:10, 40 min)

Bring your own script to the finish line. Two to three minutes each, on camera, in breakout rooms of five if the class is big (the instructor moves between rooms):

1. **Before:** your own script, or one finding from your REVIEW.md or INVENTORY.md.
2. **After:** the same thing in your module.
3. **Proof:** run your tests live, or show your green CI run.
4. **The prompt:** the one prompt that did the most work for you.
5. **Next:** what you'll ship on Monday.

No script of your own? Present the kit module you're proudest of.

---

# Appendix A · Checkpoint summary

| Lab | You should have |
|---|---|
| S | Paid plan, Claude Code signed in, pwsh 7.4+, Pester 5.6.1, both repos at their pinned commits |
| 1 | Plan mode, `/usage`, rewind all used |
| 2 | `docs/build-order.md` with a Mermaid flowchart |
| 3 | REVIEW.md naming the 3 bugs, CLAUDE.md committed |
| 4 | INVENTORY.md, inventory-headless.csv |
| 5 | Branch feature/health-report, ADHealthReport module loads, 8 functions |
| 6 | 14+ green tests, crash test caught, analyzer clean, parse hook |
| 7 | Deny rules incl. a `PowerShell(` rule, a refused force push |
| 8 | RunbookKit green, Claude refused at approval |
| 9 | Learn + read-only Azure MCP in .mcp.json, ConnectKit green (18+), MFA proven from the token |
| 10 | IntuneDeviceKit green, no AzureAD/ADAL left |
| 11 | AzLabKit green; lab built, configured twice, deleted (or Ring 1 in Sandbox) |
| 12 | `/ps-modernize` skill, pester-writer agent, headless reviews |
| 13 | Parser in PowerShell and Python, both green against one golden file, CI workflow |
| 14 | README, CHANGELOG, v1.0.0 tag, branch on your fork |
| BYOS | Your own script: before, after, tests, one prompt |

# Appendix B · Troubleshooting

| Symptom | Fix |
|---|---|
| `claude` not found | Close every terminal and open a new one. Then `claude doctor`. |
| Sign-in loop or "no access to Claude Code" | You're on the Free plan or the wrong account. `/logout`, then `/login` with your paid account. `/status` shows which one you're on. |
| "Usage limit reached" | `/usage` shows when it resets. Switch to a smaller model with `/model`, or keep going with the Kit answer and catch up. |
| Claude can't run PowerShell on a Mac | Set `CLAUDE_CODE_USE_POWERSHELL_TOOL=1` (Lab 1, step 4) and make sure `pwsh` is on your PATH. |
| PowerShell tool vanished on Windows after adding a deny rule | You added a `Bash(...)` rule with no `PowerShell(...)` rule. Add one (Lab 7). |
| Pester: `Could not find Command Test-WSMan` (or any cmdlet) | The tests must create a stub in BeforeAll before mocking it. Ask Claude to add the stub. |
| `Get-Service : A parameter cannot be found that matches parameter name 'ComputerName'` | You're on PowerShell 7. That's the bug Lab 5 fixes: use `Get-CimInstance Win32_Service`. |
| `Send-MailMessage` warning about being obsolete | Expected. Lab 5 replaces it with Microsoft Graph. |
| Graph: `Insufficient privileges` | `Connect-IntuneKit -Mode Act` for actions; your test account needs an Intune admin role. |
| `az` returns nothing and nothing fails | Native tools don't throw. Check `$LASTEXITCODE`, or go through `Invoke-AzCli`. |
| run-command script arrives mangled | Pass it as `--scripts @file`, never inline. |
| Headless output isn't valid JSON | Add "No prose, no code fence" to the prompt; wrap `ConvertFrom-Json` in try/catch. |
| You edited a module but nothing changed | `Import-Module ... -Force`, or open a new PowerShell window. |
| Claude changed files you didn't want | `git restore .`, or Esc Esc and rewind. |
| Fell behind | Copy the matching folder from `Kit/Examples/` and commit. |
