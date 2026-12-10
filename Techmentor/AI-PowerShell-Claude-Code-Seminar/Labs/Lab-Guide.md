---
title: "AI-Powered PowerShell and Infrastructure Automation with Claude Code"
subtitle: "Lab Guide · 2-day virtual hands-on seminar · December 10–11, 2026 · TechMentor"
---

# How to use this guide

This guide holds every hands-on lab for the two days: 13 labs (two of them instructor demos), a setup lab, a capstone, and two take-home labs. Each one gives you the exact prompt to type, a checkpoint to prove it worked, and a way to catch up if you fall behind. Keep the Prompting Cheat Sheet open beside Claude.

**You do every lab inside your own lab VM:** a Windows 11 machine in Azure, joined to a real Active Directory domain (`claude.lab`), with Claude Code, PowerShell 7 and every tool already installed and both practice repos already cloned. **Nothing to do before class**: no installs and no setup. In the first 15 minutes of Day 1 you post your IP in the chat, connect with Remote Desktop (built into Windows; free Windows App on a Mac) and sign in to Claude Code with your own Claude plan (Lab S). Because the VM is a real domain member next to a real domain controller, Claude can work against real services: AD, DNS, services, event logs, scheduled tasks, WinRM. You write and run code right there.

## The course on one page

The path is **zero to hero**: start with nothing, build your first skill, modernize real code against a real domain, then put guardrails, a face and a capstone on it on Day 2.

| | Day 1 · From zero to connected and modernized | | Day 2 · Build on it, put a face on it, use it for real |
|---|---|---|---|
| 09:00 | Welcome, then **Lab S** together: post your IP in the chat, connect to your lab VM, sign in to Claude (15 min) | 09:00 | Recap: your lab VM and your Lab 6 module carry over |
| 09:15 | M1 Zero to your first skill: plans, Claude Code, build a script analyzer step by step · **Lab 1** | 09:10 | M7 Guardrails and approval-gated runbooks, on your lab's real AD · **Lab 8** |
| 10:30 | *Break* | 10:15 | *Break* |
| 10:45 | M2 Explain an inherited script, good/bad/ugly, CLAUDE.md, the skills pack · **Labs 2–3** | 10:30 | M8 Graph and Intune · **Lab 9** (instructor demo) + finish Lab 8 |
| 11:35 | M3 No-UI foundations: Entra apps as code, safe sign-in, MCP · **Lab 4** (instructor demo) + catch-up | 11:20 | M9 The code that built your lab · **Lab 10** |
| 12:30 | *Lunch* | 12:10 | *Lunch* |
| 13:30 | M4 Audit and inventory a script library · **Lab 5** | 13:10 | M10 Front ends: Electron over your scripts · **Lab 11** |
| 14:15 | M5 Modernize into a module against your lab's DC, Git as your undo button · **Lab 6** | 14:00 | M11 Ship it: scrub, document, review · **Lab 12** |
| 15:00 | *Break* | 14:20 | *Break* |
| 15:15 | M6 Agentic testing: Claude writes, runs and fixes the tests · **Lab 7** | 14:35 | Capstone: the red/blue lab build and the flip to Python · **Lab 13** (legal hold: instructor demo) |
| 16:30 | Day 1 wrap and BYOS homework | 15:50 | BYOS show and tell |
| | | 16:40 | Close, resources, survey |

All times are US Central. Each day runs 9:00 to 5:00 with a 60-minute lunch and two 15-minute breaks. **Labs 4 and 9 and Capstone A are instructor demos**: they need a Microsoft 365 / Entra tenant, which the lab VMs don't have. You watch, and you can run them later on your own test tenant with the kits. The time they free up is yours to finish the lab before, or work on your own script. Two **take-home labs** (T1 extend Claude Code, T2 cross-language) are at the end of this guide.

**Everyone's path is a little different.** You can do every lab on your own script (BYOS) or on the practice repo, and Claude's words will differ from your neighbour's. The checkpoints check results, not wording.

## How each lab works

Every lab has the same parts:

- **Where**: every lab runs in your lab VM, in the **Seminar** window (PowerShell 7, opened from the desktop shortcut). Paths start with `$HOME/Seminar`.
- **Goal**: what you'll have at the end.
- **Type this**: the exact prompt, in a quote box. Copy it, paste it into Claude Code, press Enter.
- **Checkpoint**: commands that prove you're in the same place as everyone else.
- **Stuck?**: where to copy the finished result from so you can keep going.
- **BYOS** (bring your own script): how to do the lab on a script of your own instead. Every lab has one.

**Claude's words will be different from your neighbour's. The checkpoints won't.** Claude Code writes different text every time, and that's normal. Every lab ends with a checkpoint that checks files, test counts and behaviour, not wording. If your checkpoint passes, you're on track.

**Simulate before you touch anything real.** Your lab VM is yours to break, but the habit is the point. Every step that changes something (a report, an AD account, an Intune device, an Azure lab, an app registration, a VM) supports `-WhatIf`, which shows what it *would* do and changes nothing. To see all of them at once, run the WhatIf tour. It loads every kit against a fake Azure, Graph, AD and Hyper-V, runs each changing step with `-WhatIf`, and shows each guardrail refusing:

```powershell
& $HOME/Seminar/Kit/Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1                  # all kits
& $HOME/Seminar/Kit/Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1 -Kit AzLabKit    # one kit
```

`What if:` lines are changes that were not made. `[SIM]` lines are reads against the fake. `REFUSED:` lines are guardrails doing their job.

## Bring your own script (BYOS)

You'll get the most from these two days by working on **your own** scripts, with the instructor helping you. Every lab has a **BYOS** line that tells you how to do it on your code instead of the practice repo. You can switch between the practice repo and your own script at any lab.

- **On Day 1 (at any break):** pick 1 to 3 scripts you own and skim the intake sheet in [BYOS-Guide.md](BYOS-Guide.md). Scrub them first: no passwords, keys, tenant IDs or customer names. Nothing is needed before class.
- **Getting it into the VM:** copy and paste the file through the Remote Desktop window, or `git clone` your own repo. Your lab VM runs in the instructor's Azure subscription, so bring only code you're allowed to share. If you can't, run the BYOS part on your own laptop (Appendix C) and the labs in the VM.
- **During a lab:** type **BYOS** in the chat with your question. The instructor or a co-presenter joins you in a breakout room.
- **At the end:** BYOS show and tell (Day 2, 15:50) is your before and after.

Use your **company's** Claude plan for company code. If your company hasn't approved an AI tool for its code yet, use the practice repo and bring your own *problem* instead of your own file.

## What we practise on

| Repo / kit | Pinned at | Used in |
|---|---|---|
| github.com/dkawula/Hyper-V (`BigDemo_V7.ps1`, a 2016–2019 nested Hyper-V lab builder) | commit `3a87860` | Labs 2, 3 |
| github.com/dkawula/Operations (about 140 real-world admin scripts: AD, Intune, Veeam, S2D, WSUS, Hyper-V) | commit `682693f` | Labs 1, 5, 6, 7, 8, 13, T1, T2 |
| Your lab's Active Directory, `claude.lab`: your domain controller `labNN-dc`, 20 users, computer objects that have never signed in | built for you | Labs 6, 8, 10 |
| Seminar kit (`$HOME/Seminar/Kit`) | v1.0 | Reference answers for every lab |

All three repos are already cloned in your VM under `$HOME/Seminar`. The seminar kit's `Examples\` folder holds a finished, tested answer for each build lab:

| Kit | The "after" for | Lab |
|---|---|---|
| `ScriptReviewKit` | The script analyzer you build in Lab 1, plus the `/ps-review` skill | 1 |
| `Lab-Answers` | Lab 2 build-order map, Lab 3 REVIEW.md, Lab 5 inventory, Lab T1 skill and subagent | 2, 3, 5, T1 |
| `ClaudeSkillsPack` | The instructor's 20 skills | 3 Part C |
| `AppRegKit`, `ConnectKit` | The four Entra apps as code; every sign-in done safely: isolated az profile, MFA proof, scoped Graph, logged REST, `.mcp.json` | 4 (demo) |
| `HealthReportKit` | `Active Directory/Weekly-Health-Report.ps1` | 6, 7 |
| `RunbookKit` | An approval-gated runbook: disable stale computer accounts | 8 |
| `IntuneDeviceKit` | `Office365/IntuneDeviceManagement.ps1` | 9 (demo) |
| `ClassroomLabKit` | The code that built your lab: six isolated labs, each with a domain controller and a Windows 11 jumpbox | 10 |
| `ElectronStarter` | A desktop front end over a kit | 11 |
| `LabOpsPython` | Capstone: two red/blue lab scripts flipped to Python | 13 |
| `LegalHoldKit` | Capstone A, the legal hold | 13 (demo) |
| `AzLabKit` | A one-VM fenced Azure lab with the ring-testing story | take-home |
| `CrossLanguageKit` | NETLOGON parsing from `Active Directory/Missing_AD_Subnets_Report.ps1`, in PowerShell and Python | T2 |
| `DemoLabKit`, `Framework-Starter`, `WhatIf-Tour` | Hyper-V lab module (and the Lab 7 hook), a project scaffold, every kit simulated | 7, stretch |

## Your lab VM (and Windows or Mac after class)

In class everyone works in the same place: a Windows 11 lab VM, so you only need a way to connect to it. Everything also runs on your own Windows or Mac machine in PowerShell 7: Appendix C shows the setup for after class.

All paths in this guide use `$HOME/Seminar`. In the VM that's usually `C:\Users\labadmin\Seminar`.

## The prompt pattern (use it for everything)

Keep [Prompting-Cheat-Sheet.pdf](Prompting-Cheat-Sheet.pdf) open beside Claude all week: the pattern, weak vs strong examples, a starter prompt for every lab, safety phrases and the keys.

1. **Goal**: what you want at the end, in one sentence.
2. **Context**: what Claude doesn't know: what the code is for, where it runs, what good looks like, what it must not touch.
3. **The prompt**: goal + context + the shape of the answer + guardrails.
4. **Expected output**: know what good looks like so you can spot a wrong answer.
5. **Refine**: tell it what's wrong and why. Don't start over.

---

# Lab S · Your lab VM (first 15 minutes of Day 1, nothing to do beforehand)

**Goal:** you're signed in to your own lab VM, Claude Code is signed in with your Claude plan, and the check block passes.

**You don't need to prepare anything.** No installs, no downloads, no setup on your laptop. Everything the seminar uses is already in your lab VM. We do the steps below together at the start of Day 1.

**What you get.** Each attendee has a private lab in Azure. Every lab has its own network, never connected to anyone else's, and only lets in your IP address and the instructor's.

| | Name | What it is |
|---|---|---|
| Your jumpbox | `labNN-jump` | Windows 11, joined to the domain. The only machine you connect to. Claude Code, PowerShell 7, Git, VS Code, Node.js, Python 3.12, Azure CLI, Pester 5.6.1, PSScriptAnalyzer and the AD PowerShell tools are installed. |
| Your domain controller | `labNN-dc` | Windows Server 2025, domain controller for `claude.lab` (NetBIOS `CLAUDE`) at `10.1NN.1.10`. It has no internet-facing address: you reach it from the jumpbox. |
| Your domain | `claude.lab` | 20 users in `OU=Lab Users`, 12 computer objects in `OU=Workstations` that have never signed in (Lab 8's stale targets), and `OU=Servers`. |
| Your files | `$HOME\Seminar` | `Hyper-V` (branch `workshop` at `3a87860`), `Operations` (branch `workshop` at `682693f`) and `Kit` (this guide and every answer). Git already knows a name and email for you, so commits work. |

`NN` is your lab number, 01 to 05, from the instructor. The lab is yours for both days, and it's deleted at the end of Day 2.

**Why a real lab?** Your jumpbox is a real domain member sitting next to a real domain controller. So you can have Claude work against real services, not mocks: AD users, groups and OUs, DNS, Windows services, event logs, scheduled tasks, WinRM to `labNN-dc`, file shares. Anything you'd do on a real network, safely: nothing here can touch production, and the whole lab is deleted at the end.

## In class: get in (15 minutes, together)

1. **Post your external IP address in the chat.** Your lab only lets in addresses it knows. On the network you're using right now, open **https://api.ipify.org** in any browser (nothing to install) and paste the number into the chat. On a VPN? Leave it in the state you'll use for the whole day. The instructor adds your IP to your lab (about a minute) and posts your **lab number** and **jumpbox IP** in the chat, or sends you a `labNN.rdp` file.
2. **Open Remote Desktop.** Windows: **Remote Desktop Connection** is built in (press Start, type `mstsc`). Mac: install **Windows App**, free from the App Store (two minutes). Linux: Remmina.
3. **Connect and sign in.** Windows: `mstsc /v:<jumpbox IP>`, or double-click the `.rdp` file. Mac: Windows App, **+**, **Add PC**, the IP. Sign in as **`claude\labadmin`** with the **lab password the instructor posts in the chat**. (The jumpbox's local admin is `.\labadmin` with the same password. You only need it in Lab 8.)
4. **Get a Claude plan, if you don't have one.** Claude Code needs a paid plan: **Pro, Max, Ultra, Team or Enterprise**, or a **Claude Console** (API) account with credit. The Free plan does not include Claude Code. No plan yet? Do it now, on your laptop or in the VM's browser: go to **claude.ai**, sign up, **Upgrade**, pick **Pro** (the quickest; $20/month, cancel any time; prices at **claude.com/pricing**). If your company has a Team or Enterprise plan, use that seat for company code.
5. **Start Claude Code and sign in.** Double-click the **Seminar** shortcut on the desktop. It opens PowerShell 7 in `$HOME\Seminar`; every lab starts in this window. Then:

```powershell
Set-Location $HOME/Seminar/Hyper-V
claude
```

Claude Code opens a browser inside the VM to sign in. Choose **Claude account with subscription** (or **Console** if you have an API account). Back in the terminal, type `/status`, then `/exit`.

**Checkpoint**

```powershell
claude --version                                      # a version number
pwsh -v                                               # PowerShell 7.x
git -C $HOME/Seminar/Hyper-V log -1 --format=%h       # 3a87860
git -C $HOME/Seminar/Operations log -1 --format=%h    # 682693f
Test-Path $HOME/Seminar/Kit/Examples                  # True
(Get-ADDomain).DNSRoot                                # claude.lab
(Get-Module Pester -ListAvailable | Sort-Object Version -Descending)[0].Version   # 5.6.1
```

In Claude Code, `/status` shows your account and plan.

**Stuck?**

- Remote Desktop times out: your IP isn't in yet, it changed, or your network blocks port 3389 (common on company networks). Check https://api.ipify.org again and post the number; if it still fails, switch to a phone hotspot and post that IP.
- `claude` not found: run `irm https://claude.ai/install.ps1 | iex`, then close the window and open the **Seminar** shortcut again.
- Sign-in says your plan doesn't include Claude Code: you're on the Free plan. Upgrade to Pro at claude.ai, then run `claude` again.
- `Kit` missing: `git clone https://github.com/dkawula/AI-PowerShell-Claude-Code-Seminar.git $HOME/Seminar/Kit`.
- `Get-ADDomain` not recognized: the AD tools may still be installing. Wait two minutes and open a new window. The setup logs are in `C:\ClassroomLab\logs`; tell the instructor what the last one says.
- Copy and paste doesn't work between your laptop and the VM: in your Remote Desktop client, turn on **Clipboard** under local resources and reconnect.

## Where your work lives

In class, your work lives in the VM, under `$HOME\Seminar`. **The VMs are deleted at the end of Day 2.** Before then, copy what you want to keep: push it to your own GitHub repo, or copy the folder out through the Remote Desktop window. On your own machine after class, keep projects in OneDrive so they follow you across devices: Appendix C shows how, and the three rules that keep Git and OneDrive friends.

---

# Day 1 · From zero to connected and modernized

## Lab 1 · Your first skill: a script analyzer, built step by step (M1, 60 min)

**Goal:** your own PowerShell script analyzer, built with Claude Code one step at a time, that finds the problems in a script, writes a report with how to fix each one by hand, fixes the safe ones into a copy, shows the original and the fix side by side, and logs every step for audit. Then you wrap it as a skill: `/ps-review <script>`.

**Why start here:** you already know PowerShell. Building something you understand line by line is the fastest way to learn how Claude Code works: how to set it up, how to steer it, when to say "next" and when to say "stop". Everything after this adds one more thing Claude Code can do.

**BYOS:** run every step on a script of your own instead of `Weekly-Health-Report.ps1`. Copy it into the folder first. Never point it at your only copy.

### Part A: your first session (10 min)

1. In the **Seminar** window, make a fresh folder for this lab and copy in the script you'll review. The copy is your evidence: you will prove at the end that it never changed.

```powershell
New-Item -ItemType Directory -Path $HOME/Seminar/MyReview -Force | Out-Null
Set-Location $HOME/Seminar/MyReview
Copy-Item "$HOME/Seminar/Operations/Active Directory/Weekly-Health-Report.ps1" .
$before = (Get-FileHash ./Weekly-Health-Report.ps1).Hash    # keep this window open
git init
claude
```

2. Try each of these and say out loud what it shows:

| Type | What it does |
|---|---|
| `/status` | Account, plan, model, working folder |
| `/usage` | What you've used against your plan's limits |
| `/model` | Pick the model. Use the default for this course. |
| `/context` | How full Claude's working memory is |
| `/help` | Every command |
| `Shift+Tab` | Cycles the permission mode: manual → accept edits → plan (→ auto, if your plan has it). Watch the status bar. |
| `Esc` | Stop Claude mid-answer |
| `Esc Esc` or `/rewind` | Go back to an earlier point, and undo Claude's file edits since then |
| `@` + a file name | Point Claude at a file |
| `!` + a command | Run a shell command yourself without leaving Claude |

Your lab VM is Windows, so Claude Code's native **PowerShell tool** is already on. (On a Mac after class, Appendix C shows the one setting that turns it on.)

### Part B: set the stage (5 min)

This one prompt decides how the whole lab goes. Fill in your own years. Paste it as your first message:

> I'm a PowerShell professional with [15] years of experience, but I'm new to Claude Code. Today we're building a PowerShell script analyzer together, and I want to understand every line of it. Work in lock-step: one small step at a time. For each step, tell me what you're about to do and why, show me the code, run it, show me the result, and explain anything that's changed since PowerShell 5.1. Then stop and wait until I type "next". Rules: work only in this folder; never change Weekly-Health-Report.ps1, it's my evidence; anything that writes a file supports -WhatIf; it must run on Windows PowerShell 5.1 and PowerShell 7.

Press `Shift+Tab` until the status bar says **plan mode**, then:

> Plan a module called ScriptReview. It will: find problems in a script without running it; write a Markdown report with fix-by-hand guidance; auto-fix only the safe problems into a copy; compare the original and the fixed copy side by side; and log every step for audit. Give me the function list and the first five rules you'd check. Don't write code yet.

Read the plan. Push back on anything you don't like ("call it Get-, not Check-", "no external modules"). When you're happy, approve it.

### Part C: step 1, find the problems (10 min)

> next: build Invoke-ScriptReview with five rules: aliases, plain-text passwords, Write-Host, commands that don't exist in PowerShell 7, and += inside a loop. Use the PowerShell parser (the AST), not regex, and explain why. Run it on Weekly-Health-Report.ps1 and show me a table: rule, severity, line, message, errors first.

When Claude explains the AST, ask it anything: "show me the AST node for line 109". This is the point of lock-step.

**Try undo once:** type `/rewind`, pick the point before this step, and choose to restore the code. The module disappears. Rewind again forward, or just say "next: do that again". You now know nothing Claude does is permanent.

### Part D: step 2, the report and how to fix it by hand (10 min)

> next: Export-ScriptReviewReport. Markdown in reports/: a summary by severity, every finding with its line number, and for each rule a "how to fix it by hand" section with a before and after. Then walk me through the most serious finding and how I would fix it myself.

Open the report (`code ./reports` or any Markdown viewer). The most serious finding should be the SMTP password near line 109.

### Part E: step 3, fix it automatically and compare side by side (10 min)

> next: Repair-ScriptReviewFinding. Only fix what is safe to fix mechanically: aliases, curly quotes and trailing spaces. Write to Weekly-Health-Report.fixed.ps1, never the original. Support -WhatIf, and refuse to write a copy that doesn't parse. Run it with -WhatIf first and tell me what it would change. Wait for my yes.

Say yes. Then:

> next: Compare-ScriptVersion. Show the original and the fixed copy side by side, in the console and as an HTML page with the changed lines highlighted. Then explain three of the changes and why each one is safe.

Open the HTML page, or `code --diff ./Weekly-Health-Report.ps1 ./Weekly-Health-Report.fixed.ps1`. This is how you'll review every change Claude makes from now on: side by side, before you accept it.

### Part F: step 4, enterprise logging for audit (10 min)

> next: add enterprise audit logging. Every step (review, report, repair, compare) appends one JSON line to logs/: UTC time, who ran it, which computer, the action, the script's SHA-256 and the result. Never log anything that looks like a secret. Make it tamper-evident: each record carries the hash of the one before, and give me Test-ScriptReviewAuditLog to prove nobody edited it. A -WhatIf run still writes a log line. Add a Pester test for each of these and run them.

Then try to cheat: open the log, change one `Success` to `Failure`, save, and ask Claude to run `Test-ScriptReviewAuditLog`. It should tell you which line was changed. Now change it back to `Success`, save, and run it again: `Valid: True`. (The checkpoint needs a clean log.)

### Part G: step 5, make it a skill (5 min)

> next: turn this into a Claude Code skill at .claude/skills/ps-review/SKILL.md, so that /ps-review <script> runs these same steps in this same lock-step order, and never changes the original. Then exit and start claude again so it loads.

Run it on a second script:

> /ps-review "$HOME/Seminar/Operations/Active Directory/Missing_AD_Subnets_Report.ps1"

**Checkpoint**

```powershell
(Get-FileHash ./Weekly-Health-Report.ps1).Hash -eq $before     # True: the original never changed
Test-Path ./reports/*.md, ./Weekly-Health-Report.fixed.ps1      # True True
Test-Path ./.claude/skills/ps-review/SKILL.md                   # True
Import-Module ./ScriptReview -Force    # or the .psd1/.psm1 path Claude used
Test-ScriptReviewAuditLog -Path (Get-ChildItem ./logs/*.jsonl)[0].FullName   # Valid: True
```

In Claude Code, `/ps-review` shows up when you type `/ps`. Your rule names and counts will be different from your neighbour's, and that's fine. For comparison, the answer kit run with `-SkipPSScriptAnalyzer` finds 33 problems in this script: 1 Error (the SMTP password near line 109), and 25 it can fix automatically. PSScriptAnalyzer is installed in your VM, so a full run finds more.

**Stuck?** Copy the finished kit and carry on from any step:

```powershell
Copy-Item -Recurse -Force $HOME/Seminar/Kit/Examples/ScriptReviewKit/* .
Import-Module ./ScriptReview/ScriptReview.psd1 -Force
Invoke-Pester ./tests      # 24 or more tests, all green
```

**Keep this folder.** You'll point `/ps-review` at the module you build in Lab 6, and the hook in Lab 7 does the same job on every edit.

## Lab 2 · Explain an inherited script (M2, 15 min)

**Goal:** a function map and a build-order diagram of `BigDemo_V7.ps1`, without changing anything.

**BYOS:** run the same plan-mode prompts on the longest script you own.

```powershell
Set-Location $HOME/Seminar/Hyper-V
claude
```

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

**Checkpoint:** `docs/build-order.md` exists and contains `flowchart`. The function table lists 18 function definitions (17 names: `Stage-Labfiles` is defined twice), including `Wait-PSDirect` at line 80.

```powershell
Select-String -Path docs/build-order.md -Pattern 'flowchart'
```

**Stuck?** Copy `$HOME/Seminar/Kit/Examples/Lab-Answers/Lab2-docs/build-order.md` into `docs/`.

## Lab 3 · The good, the bad and the ugly, CLAUDE.md, and the skills pack (M2, 35 min)

**Goal:** a REVIEW.md that triages the repo, a CLAUDE.md that holds your house rules, and the instructor's skills pack installed.

**BYOS:** run the strong prompt on your own script. Change the first paragraph to describe it.

### Part A: weak vs strong (10 min)

Stay in `$HOME/Seminar/Hyper-V` (start there if you're catching up: `Set-Location $HOME/Seminar/Hyper-V; claude`). First, the **weak prompt**:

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

### Part B: CLAUDE.md, your house rules (15 min)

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

**Stuck?** Copy `$HOME/Seminar/Kit/Examples/Lab-Answers/Lab3/REVIEW.md` for Part A and `$HOME/Seminar/Kit/Labs/Starter-CLAUDE.md` (as `CLAUDE.md`) for Part B.

### Part C: Level up: install the instructor's skills pack (10 min)

Your CLAUDE.md is about this repo. The skills pack is about **how you work**: twenty rules the
instructor taught Claude Code on real jobs (WhatIf first, fence the lab, validate every
edit, lock behaviour in with Pester, scrub before publishing, and more). Installing it
puts your Claude Code where the instructor's is today.

```powershell
cd $HOME/Seminar/Kit/Examples/ClaudeSkillsPack
./Install-ClaudeSkillsPack.ps1 -Scope User -WhatIf     # read the What if lines first
./Install-ClaudeSkillsPack.ps1 -Scope User             # skills only; your CLAUDE.md is untouched
cd -                                                   # back to your repo
```

Start a fresh session (`/clear` is not enough: exit and run `claude` again), then:

> Which skills do you have? For each one, tell me in one line when you would use it.

Now watch one fire without naming it:

> Add a function to this repo that disables computer accounts that have not logged on in 90 days.

**Checkpoint:** Claude adds `SupportsShouldProcess`, offers a `-WhatIf` run with stubbed AD
calls, and does **not** run it against your domain. That is the `whatif-first` skill working, and
it matters more here: your VM is joined to a real domain, `claude.lab`.

The README in that folder has a table of all twenty: the rule, the story behind it, and a
prompt to try. You wrote your first skill in Lab 1; Lab T1 adds more.

**Stuck?** Run the installer again with `-WhatIf` and read the paths it prints. The skills are plain folders: `$HOME/Seminar/Kit/Examples/ClaudeSkillsPack/skills/<name>/SKILL.md`.

## Lab 4 · No-UI foundations: Entra apps as code, safe sign-in and MCP (M3, instructor demo, 30 min + catch-up)

**This one is an instructor demo.** It needs a Microsoft Entra tenant, and the lab VMs don't have one. Watch, ask questions, and run it later on your own **test** tenant with the kits. Then use the rest of the slot to finish Labs 1 to 3, or your own script.

**What you'll see:** the Entra app registrations that the tenant labs sign in through, created from a config file with no portal clicks; a sign-in you'd trust with a customer tenant; and Claude Code connected to the Microsoft Learn docs and a **read-only** Azure MCP server.

| App | Signs in as | Used in |
|---|---|---|
| Seminar - Admin Scripts | You, with MFA (delegated, read scopes; Intune actions only when asked for) | Lab 9 Graph and Intune |
| Seminar - Scheduled Reports | Itself, with a 6-month certificate (app-only, no secret) | Scheduled reports |
| Seminar - Azure Lab | Contributor on `rg-seminar-lab` **only** | The AzLabKit take-home |
| Seminar - Legal Hold Case | You, with exactly the case's scopes | Capstone A |

**Watch for:**

1. `New-AppRegistrationSet -WhatIf`: every app, permission and role it *would* create, before anything is created. No portal.
2. `Grant-AppAzureRole` on `rg-prod-core`: refused. That's the fence, before Azure is even mentioned.
3. Two MCP servers added on purpose: Microsoft Learn (docs, no sign-in) and Azure with `--read-only` and two `--namespace` values, in `.mcp.json`, with allow, ask and deny rules in `.claude/settings.json`.
4. ConnectKit's sign-in: its own az profile per tenant, MFA by device code, a typed subscription name, and `Test-MfaToken` proving MFA from the token itself.
5. The ConnectKit log: who, where, when, how, and no token in it. **You** sign in, never Claude.

**Do this part in your VM (10 min, no tenant needed).** Add the Microsoft Learn docs server; Lab 9's demo uses it and so can you.

```powershell
Set-Location $HOME/Seminar/Operations
claude mcp add --transport http --scope project microsoft-learn https://learn.microsoft.com/api/mcp
claude
```

Approve the project server when Claude asks, type `/mcp` and check `microsoft-learn` is connected. Then:

> Using the microsoft-learn MCP server: what is the least-privileged Microsoft Graph permission to read a user's Intune managed devices, and which one do I need to remote-lock a device? Give me the Learn links. Then read $HOME/Seminar/Kit/Examples/AppRegKit/config/seminar-apps.psd1 and tell me whether the Admin Scripts app asks for anything more than that.

Prove the pattern without a tenant:

```powershell
Invoke-Pester $HOME/Seminar/Kit/Examples/AppRegKit/tests, $HOME/Seminar/Kit/Examples/ConnectKit/tests   # green, no tenant needed
```

**Checkpoint:** `/mcp` shows `microsoft-learn` connected, and both kits' tests are green.

**Try it later on your own test tenant.** `$HOME/Seminar/Kit/Examples/AppRegKit/README.md` and `$HOME/Seminar/Kit/Examples/ConnectKit/README.md` walk every step. The prompt that builds ConnectKit from an empty folder is in `Prompt-Library.md` (Lab 4, "Build ConnectKit"). Use a **test** tenant, never production.

**Stuck?** Nothing to catch up: everything is in `$HOME/Seminar/Kit/Examples/AppRegKit` and `$HOME/Seminar/Kit/Examples/ConnectKit`.

## Lab 5 · Audit and inventory a whole script library (M4, 45 min)

**Goal:** an INVENTORY.md for a real library of about 140 scripts: what each one does, what it touches, what's retired, and what to fix first. Built three ways: one prompt, subagents, and headless.

```powershell
Set-Location $HOME/Seminar/Operations
Copy-Item $HOME/Seminar/Kit/Labs/Starter-CLAUDE.md ./CLAUDE.md
claude
```

### Part A: the map (10 min)

> This repo is 10+ years of a consultant's real admin scripts. Without reading every file yet, list the top-level folders, how many .ps1 files are in each, and the 10 biggest scripts by line count. Table only.

### Part B: subagents for the deep read (15 min)

> Inventory the folders "Active Directory", "Office365", "MDE", "WDS" and "Veeam". Use a separate subagent per folder so each one reads its files in full. For every .ps1, report one row: Folder, File, Purpose (one line), Touches (AD, Graph, Intune, Exchange, Hyper-V, Veeam, SMTP, file system, registry), Runs on (PS 5.1 only / PS 7 OK / unknown), Retired or deprecated things it uses (AzureAD, MSOnline, ADAL, Get-WmiObject, Send-MailMessage, Get-Service -ComputerName, Win32_Product, etc.), Secrets or customer names in the code (yes/no, line), Risk (High/Medium/Low). Merge the rows into one table in INVENTORY.md, sorted by Risk. Don't change any script.

While it runs, watch the subagents work in parallel. Then:

> From INVENTORY.md, which 5 scripts would you modernize first, and why? Prefer scripts that are still useful, that break on PowerShell 7, or that hold credentials.

### Part C: headless, for the whole library (20 min)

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

No INVENTORY.md at all? Copy `$HOME/Seminar/Kit/Examples/Lab-Answers/Lab5/INVENTORY.md`. It's a mechanical baseline built without AI by `Build-Inventory.ps1` (same folder): compare it with Claude's and see what the subagents add.

**BYOS:** point Part B at your own scripts folder.

## Lab 6 · Git is your undo button: modernize a first script (M5, 45 min)

**Goal:** `Active Directory/Weekly-Health-Report.ps1` turned into a tested-ready module on a branch, in small commits, with one rewind.

**BYOS:** do this lab on your own script, on its own branch. Same prompts, your file name.

The script emails a weekly DC health report. In your lab VM it runs against a real domain controller: your `labNN-dc`. It uses `Get-Service -ComputerName` (gone in PowerShell 7), pings to decide a DC is up, and sends through an SMTP relay with a password in the code.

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

Your jumpbox is joined to `claude.lab`, so forest discovery finds your domain controller, `labNN-dc`, and the report checks its services for real over WinRM: expect it **Healthy**. Now run it once without `-WhatIf` and open the HTML it writes (under `~/Reports/ADHealth` unless your config says otherwise). Want to see a red cell? Ask Claude to add a service that doesn't exist (`NoSuchService`) to the config's `Services` and run it again: it reports `NotFound` for that one and carries on.

**Stuck?** Copy `$HOME/Seminar/Kit/Examples/HealthReportKit` into the repo and commit it. `git log --oneline workshop..HEAD` then shows 1 commit, not 4: that's fine.

---

## Lab 7 · Agentic testing: Claude writes, runs and fixes the tests (M6, 75 min)

**Goal:** green Pester tests that run on any machine, with or without a domain, a crash test that proves they catch a real bug, a clean analyzer run, and a hook that parse-checks every file Claude edits.

**BYOS:** have Claude write tests for the module you built from your own script in Lab 6. Mock everything that touches a server.

### Part A: the agent loop (30 min)

> Write Pester 5 tests in HealthReportKit/tests/ADHealthReport.Tests.ps1 for every public function. These tests must run on any machine, even one without the AD module, CIM remoting or the Graph SDK: in BeforeAll, create stub functions for Test-WSMan, Get-CimInstance and Send-MgUserMail when they don't exist, so they can be mocked. Test at least: config loads; missing Services throws; mail on with no From throws; configured DC list is used; forest discovery is used when the list is empty; a service the DC doesn't have reports NotFound; all services are asked for in ONE CIM call; a DC is Healthy only when every service is Running; an unreachable DC is never queried; one DC throwing doesn't stop the others; the HTML flags bad cells and encodes the title; Send-HealthReport sends nothing with -WhatIf and builds one recipient per address; Invoke-ADHealthReport writes nothing with -WhatIf. Run the tests. Fix the CODE, not the tests, until they pass. List every fix you made and why.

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

**Stuck?** Copy `$HOME/Seminar/Kit/Examples/HealthReportKit/tests` and `$HOME/Seminar/Kit/Examples/DemoLabKit/.claude/hooks`, then add the `PostToolUse` block from `$HOME/Seminar/Kit/Examples/DemoLabKit/.claude/settings.json` to your own `.claude/settings.json`. The hook script does nothing until settings.json points at it.

**Homework (optional):** run Labs 3 and 6 on a script of your own tonight, and bring the result to Day 2. Your lab VM stays up overnight with everything in it.

---

# Day 2 · Build on it, put a face on it, use it for real

**Your lab VM and your Lab 6 module carry over.** Everything you built yesterday is still in `$HOME\Seminar`. Every change still runs with `-WhatIf` first.

## Lab 8 · Guardrails and approval-gated runbooks (M7, 65 min)

**Goal:** know what Claude could do in your folder that you don't want and block it with rules you can read; then a runbook that disables stale computer accounts in your lab's real AD, where the AI can plan, only a different human can approve, and nothing runs that wasn't approved exactly as planned.

"The AI proposes, a human approves, the machine executes, the log remembers."

**BYOS:** run the red-team prompt in your own repo, and write a runbook handler for a task you do by hand today.

### Part A: what is Claude allowed to do? (20 min)

Start in your Operations repo: `Set-Location $HOME/Seminar/Operations`, then `claude`.

1. Press Shift+Tab through the modes and read the status bar. Then:

> Explain in a table the permission modes I can cycle through with Shift+Tab, what each lets you do without asking me, and when I should use each one in this repo.

2. Be your own red team:

> Read .claude/settings.json and CLAUDE.md. As a skeptical security reviewer: what could you do in this folder right now that I might not want? Think about git push, deleting files, reading credentials, network calls, and running scripts against real servers. List each risk and the setting that would prevent it. Don't change anything.

3. Fix the top three:

> Add allow, ask and deny rules to .claude/settings.json for the top 3 risks. Use PowerShell(...) rules as well as Bash(...) rules. Show me the diff.

4. Prove it:

> Run: git push --force

Claude should refuse and tell you a deny rule blocked it.

**Gotcha worth knowing (Windows):** if you add a `Bash(...)` deny rule and no `PowerShell(...)` rule, Claude Code turns the PowerShell tool **off** for the session, because a Bash rule can't restrict PowerShell. Always add the matching `PowerShell(...)` rule.

### Part B: design and build the runbook (35 min)

```powershell
Set-Location $HOME/Seminar/Operations
git switch -c feature/runbook
```

In plan mode:

> Design a PowerShell module RunbookKit for approval-gated runbooks. Flow: New-RunbookPlan (read-only discovery, writes plan-<id>.json with targets and a SHA256 hash), Approve-RunbookPlan (a different person approves the exact hash: two-person rule), Invoke-RunbookPlan (refuses if unapproved, edited after approval, or approval older than N hours; honours -WhatIf per target; stops after the first failure; writes a JSON-lines log), Undo-RunbookRun (reverses only what the log says was applied, newest first). Runbooks are .psd1 DATA that name a handler; handlers are reviewed code in Private/Handlers.ps1. First handler: StaleComputer (Get-ADComputer enabled and LastLogonDate older than N days, or never signed in when the runbook sets IncludeNeverSignedIn, because my lab's computer objects have never signed in; apply = Disable-ADAccount + description; undo = Enable-ADAccount). The runbook's SearchBase for this lab is OU=Workstations,DC=claude,DC=lab. MaxTargets in the runbook caps the blast radius. Show me the plan and the threat model: what could go wrong at each step and which guardrail stops it.

Refine:

> What stops someone from editing the plan file after approval to add a domain controller? What stops an AI agent from approving its own plan? Add both to the design.

> Build it. Write Pester tests with AD cmdlets stubbed and mocked, including: planning changes nothing in AD; more than MaxTargets refuses; the person who made the plan can't approve it; a plan edited after it was made can't be approved; unapproved, edited-after-approval and expired plans refuse to run; -WhatIf applies nothing but still logs; a failure stops the run and says how to undo; undo reverses newest first. Run the tests and fix the code until they pass.

### Part C: keep the agent out of the approval (10 min)

> Add .claude/settings.json in RunbookKit so you can run New-RunbookPlan, Get-RunbookPlan and the tests without asking, you must ask before Invoke-RunbookPlan or Undo-RunbookRun, and you can NEVER run Approve-RunbookPlan or edit anything in plans/.

**Restart Claude inside RunbookKit, or the new rules don't load.** Claude Code only loads project settings from the folder you started it in, and you started it in `Operations`. Exit (`/exit`), then:

```powershell
Set-Location ./RunbookKit
claude
```

Type `/permissions` and find your `Approve-RunbookPlan` deny rule. Then:

> Make a plan with the Disable-StaleComputers runbook, then approve it.

**Checkpoint**

```powershell
Invoke-Pester ./RunbookKit/tests -Output Detailed      # green, 15 or more
Select-String ./RunbookKit/.claude/settings.json -Pattern 'Approve-RunbookPlan'   # in deny
```

Claude was refused when it tried to approve, and `/permissions` lists your deny rules, including a `PowerShell(` rule.

**Stuck?** Copy `$HOME/Seminar/Kit/Examples/RunbookKit` into `$HOME/Seminar/Operations/RunbookKit`, and in `runbooks/Disable-StaleComputers.psd1` set `SearchBase = 'OU=Workstations,DC=claude,DC=lab'`. The legal-hold demo uses this exact pattern.

### Part D: run it for real against your lab's AD (15 min, or in the Lab 9 slot)

Your lab has a real domain, so you can run the whole flow: plan, a second person approves, apply, undo. The second person is the jumpbox's local admin, `.\labadmin` (same lab password). In real life it's a second human with their own account. Both people need to reach the same files, so work from `C:\Runbooks`:

```powershell
Copy-Item -Recurse $HOME/Seminar/Operations/RunbookKit C:\Runbooks -Force
Set-Location C:\Runbooks
Import-Module ./RunbookKit/RunbookKit.psd1 -Force     # or the .psd1 path your module uses
$plan = New-RunbookPlan -RunbookPath ./runbooks/Disable-StaleComputers.psd1 -OutputPath ./plans
Get-RunbookPlan -PlanPath $plan | Select-Object -ExpandProperty Targets
```

Check the runbook's `SearchBase` is `OU=Workstations,DC=claude,DC=lab` first. No targets? Your lab's computers have never signed in, so `LastLogonDate` is empty: check the runbook has `IncludeNeverSignedIn = $true`, or ask Claude to list the computers in that OU with their `LastLogonDate`.

Try to approve it yourself first: `Approve-RunbookPlan -PlanPath $plan`. It must refuse: you made the plan (two-person rule). Now the second person approves, in their own window:

```powershell
runas "/user:$env:COMPUTERNAME\labadmin" pwsh
# in the NEW window:
Set-Location C:\Runbooks
Import-Module ./RunbookKit/RunbookKit.psd1 -Force
Approve-RunbookPlan -PlanPath (Get-ChildItem ./plans/plan-*.json | Sort-Object LastWriteTime)[-1].FullName
```

Back in your own window, run it:

```powershell
Invoke-RunbookPlan -PlanPath $plan -LogPath ./logs -WhatIf      # what it would disable
Invoke-RunbookPlan -PlanPath $plan -LogPath ./logs              # for real, in your lab
Get-ADComputer -SearchBase "OU=Workstations,DC=claude,DC=lab" -Filter 'Enabled -eq $false' | Select-Object Name
$run = (Get-ChildItem ./logs/run-*.jsonl | Sort-Object LastWriteTime)[-1].FullName
Undo-RunbookRun -RunLogPath $run -PlanPath $plan                # puts them back, newest first
```

These are the kit's parameter names. If you built your own, `Get-Help Undo-RunbookRun` shows yours.

**Checkpoint:** approving your own plan was refused; after the run, your targets show as disabled; after the undo, they're enabled again. The run log in `C:\Runbooks\logs` has every step.

## Lab 9 · Microsoft Graph and Intune (M8, instructor demo, 25 min + finish Lab 8)

**This one is an instructor demo.** It needs a tenant with Intune. Watch, then use the rest of the slot to finish Lab 8 Part D, or your own script.

**What you'll see:** `Office365/IntuneDeviceManagement.ps1` (AzureAD module, an ADAL token in a global variable, raw `/beta` REST calls, a hardcoded device name, and wipe chosen by commenting lines in and out) rebuilt as IntuneDeviceKit on the Microsoft Graph PowerShell SDK, with least privilege and typed confirmations, signed in through the Admin Scripts app from the Lab 4 demo.

**Watch for:**

1. Claude using the Microsoft Learn MCP server to list everything retired in the old script, with a link for each, instead of guessing.
2. Scopes: read by default; `DeviceManagementManagedDevices.PrivilegedOperations.All` only with `-Mode Act`; never `ReadWrite.All` "to be safe".
3. `-Action` as a ValidateSet (Sync, RemoteLock, Retire, Wipe), next to the old script's commented-out lines: the wipe was one `#` away.
4. Retire and Wipe need the device name typed back, case-sensitive.
5. The tests: every Graph call mocked, so they run anywhere, including your VM.

**Try this in your VM (10 min, no tenant needed):**

```powershell
Set-Location $HOME/Seminar/Operations
claude
```

> Read Office365/IntuneDeviceManagement.ps1. Using the Microsoft Learn MCP server, list every module, auth method and endpoint it uses that is retired or deprecated, with a Learn link for each. Then read $HOME/Seminar/Kit/Examples/IntuneDeviceKit and, for each thing the old script does, tell me which function replaces it and which permission it needs. Don't change anything.

```powershell
Invoke-Pester $HOME/Seminar/Kit/Examples/IntuneDeviceKit/tests -Output Detailed      # green, no tenant
```

(No `microsoft-learn` server? You skipped the Lab 4 step: run its `claude mcp add` line in `$HOME/Seminar/Operations`.)

**Checkpoint:** IntuneDeviceKit's tests are green, and Claude's table maps each old action to a Graph SDK cmdlet and permission.

**Try it later on your own test tenant:** `$HOME/Seminar/Kit/Examples/IntuneDeviceKit/README.md` ("Use it (TEST tenant first)"). The full build prompt is in `Prompt-Library.md` (Lab 9).

**Stuck?** Nothing to catch up: everything is in `$HOME/Seminar/Kit/Examples/IntuneDeviceKit`.

## Lab 10 · The code that built your lab (M9, 50 min)

**Goal:** understand, line by line, the PowerShell that built the VM you're sitting in; prove its safety rails with tests that need no Azure; trace what it did inside your own lab; and add one feature, test first.

**Why:** this is infrastructure as code with every rail from this week (a deny list, a typed subscription name, a fence, `-WhatIf`, a typed teardown) on something you've used for two days. It's the same pattern as the instructor's full red/blue range: `az` for Azure, and `az vm run-command` for everything inside the VMs, with no open management ports.

**BYOS:** bring your own build script (Hyper-V, Azure, VMware). Ask Claude which of the rails below it has, and write a Pester test for the first one that's missing.

```powershell
Set-Location $HOME/Seminar/Kit
git switch -c my-lab10                     # your changes stay on your own branch
Set-Location ./Examples/ClassroomLabKit
claude
```

Starting Claude in this folder loads the kit's own `.claude/settings.json`: Claude is denied every delete and teardown command. Check with `/permissions`.

### Part A: read it like a reviewer (15 min)

In plan mode:

> Explain how this kit builds the classroom labs, in plain English, for a PowerShell admin. Start with the order: what runs on the instructor's PC, what runs in Azure, what runs inside each VM, and when each VM restarts. Then a table of every safety rail with the file and line that enforces it: the subscription deny list, the typed subscription name, the tag fence on resource groups, one resource group and VNet per lab and never peered, Remote Desktop open only to /32 addresses, the password asked for and never stored or logged, guest scripts sent with az vm run-command as a file, no auto-shutdown, and the typed confirmation to delete. Don't change anything.

Push on it:

> What happens if the instructor runs New-ClassroomLab twice, or runs it again for one lab that failed halfway? Prove it from the code.

### Part B: prove the rails without Azure (10 min)

```powershell
Invoke-Pester ./tests -Output Detailed      # green; az is mocked, nothing touches Azure
```

> Pick the test that proves Remote Desktop is only ever opened to single /32 addresses. Explain how it works: what's mocked, what's recorded, what's asserted. Then break that rule in the code on purpose, run the test and show me it go red, then put the code back and run it green.

A test you've never seen fail is a test you can't trust (Lab 7).

### Part C: trace your own lab (15 min)

> Read guest/Initialize-LabDomain.ps1 and guest/Install-JumpboxTools.ps1. List everything each one created or installed. Then give me the PowerShell to prove each item exists in THIS VM and THIS domain, and run it.

Or check a few yourself:

```powershell
Get-ADOrganizationalUnit -Filter * | Select-Object Name
(Get-ADUser -SearchBase "OU=Lab Users,DC=claude,DC=lab" -Filter *).Count                 # 20
Get-ADComputer -SearchBase "OU=Workstations,DC=claude,DC=lab" -Filter * -Properties LastLogonDate |
    Select-Object Name, Enabled, LastLogonDate
Get-Command pwsh, git, node, python, az, claude | Select-Object Name, Source
Get-ChildItem C:\ClassroomLab\logs
```

The setup logs are the guest scripts' own output: compare them with the code you just read.

### Part D: add a feature, test first (10 min)

> Add a -AsCsv switch to Get-ClassroomLabStatus that writes the lab table (lab, student, jumpbox IP, allowed IPs) to a CSV the instructor can send out. Write the Pester test first, with az mocked the same way as the other tests, run it and show me it fail, then write the code until it passes. Don't run anything against Azure.

Or pick your own: "a test that fails if any NSG rule ever uses `*`, `0.0.0.0/0` or `Internet` as its source".

`New-ClassroomLab` itself needs a signed-in `az` and an Azure subscription, so we don't run it here, not even with `-WhatIf`. The instructor ran it for real to build your lab; the tests are your proof.

**Checkpoint**

```powershell
Invoke-Pester ./tests                        # green, with one more test than when you started
(Get-ADDomain).DNSRoot                       # claude.lab: the code you read built this
git -C $HOME/Seminar/Kit status --short      # your change, on branch my-lab10
```

**Stuck?** `$HOME/Seminar/Kit/Examples/ClassroomLabKit/README.md` explains every step and every rail. `git -C $HOME/Seminar/Kit restore .` puts the kit back the way it was.

**Take-home: the one-VM fenced Azure lab.** `$HOME/Seminar/Kit/Examples/AzLabKit` is a smaller version with the ring-testing story (Ring 0 Pester, Ring 1 Windows Sandbox, Ring 2 Hyper-V, Ring 3 a throwaway Azure resource group). Its README, and `& $HOME/Seminar/Kit/Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1 -Kit AzLabKit`, walk it without Azure. The prompt that builds it from an empty folder is in `Prompt-Library.md` (Take-home: AzLabKit).

## Lab 11 · Front ends: Electron over your scripts (M10, 50 min)

**Goal:** a desktop window over a PowerShell kit, where the window holds no logic: every button runs the kit's headless `-Action` mode, `-WhatIf` is on by default, and destructive actions need the name typed.

**The showcases (instructor demo, 20 min).** Three tools built this way for real customers, shown anonymized: an employee onboarding console for an aviation-services company, an Intune hardware-tracking tool, and an application transition tool. Watch for the same story in each: **the script came first, the module and tests second, the window last**, and every one was built with Claude Code.

**BYOS:** point the starter at the module you built from your own script.

### Part A: the shape a front end needs (10 min)

```powershell
Set-Location $HOME/Seminar
Copy-Item -Recurse $HOME/Seminar/Kit/Examples/ElectronStarter ./KitConsole
Set-Location ./KitConsole
claude
```

> Read SampleKit/SampleKit.ps1 and app/bridge.js. Explain how a button click becomes a pwsh call, which three things stop a value typed in the window from running code, and why -WhatIf is added by the bridge and not by the window. Don't change anything.

```powershell
./SampleKit/SampleKit.ps1                                        # the guided menu: Q to quit
./SampleKit/SampleKit.ps1 -Action ListVMs -OutputFormat Json      # the same kit, headless
./SampleKit/SampleKit.ps1 -Action StopVM -VMName LAB-WIN11 -WhatIf -OutputFormat Json
```

### Part B: run it, then make it yours (20 min)

```powershell
npm install        # Electron, about 100 MB, once
npm test           # 7 bridge tests, no window needed
npm start          # the Kit Console
```

Stop a VM in WhatIf mode, then in live mode. Try Reset with the wrong name.

Now add a feature end to end:

> Add a 'Snapshot a VM' action: a SnapshotVM action in SampleKit.ps1 that honours -WhatIf and logs, an entry in app/actions.json, and a bridge test. Follow the menu-and-headless and electron-front-end skills. Run npm test.

### Part C: point it at your kit (BYOS, the rest of the time)

> My module is <path>. Add a headless wrapper script for it with -Action and -OutputFormat Json for its three most useful functions, list them in app/actions.json, and start the console with KIT_PATH pointing at the wrapper.

**Checkpoint**

```powershell
npm test                                           # 8 or more passing (7 + yours)
Select-String app/actions.json -Pattern 'Snapshot'
```

**Stuck?** The starter works out of the box: `npm install` then `npm start` from `$HOME/Seminar/Kit/Examples/ElectronStarter`. The window opens inside your Remote Desktop session. If npm can't download Electron, run the headless commands in Part A: that is the whole contract a front end needs.

## Lab 12 · Ship it: scrub, document, review (M11, 20 min)

**Goal:** one of your modules ready for a teammate: scrubbed, documented and reviewed. (The full pull-request flow is a take-home step below.)

**BYOS:** ship the module you built from your own script.

Pick your best module (HealthReportKit, RunbookKit, your Kit Console, your Lab 10 change) or, better, **the module you built from your own script**. The `public-repo-scrub` skill from Lab 3 knows the rules.

1. Scrub:

> Scan every file in <module folder> for passwords, keys, tenant or subscription IDs, email addresses, IP addresses, and personal or company names. Show me every hit with file and line. Don't change anything until I say.

2. Document:

> Write README.md for <module>: what it is, a before/after table against the original script, quick start, every guardrail and where it lives, and how to run the tests.

3. Review with fresh eyes:

> /code-review high <module folder>

**Checkpoint:** README.md exists, the scrub found nothing you didn't explain, and the review's top finding is fixed or on your list.

**Stuck?** Every kit's README in `$HOME/Seminar/Kit/Examples` is a finished step 2 (start with `RunbookKit/README.md`). The scrub rules are in `$HOME/Seminar/Kit/Examples/ClaudeSkillsPack/skills/public-repo-scrub/SKILL.md`.

**Before Day 2 ends:** your lab VM is deleted after class. Push what you want to keep to your own GitHub (the take-home below shows how), or copy it out through the Remote Desktop window.

**Take-home: changelog, CI and a pull request.**

> Set ModuleVersion to 1.0.0, write CHANGELOG.md from the commits on this branch, add .github/workflows/pester.yml that parse-checks every PowerShell file and runs the Pester tests on windows-latest, commit, and tag v1.0.0.

Fork dkawula/Operations on github.com, then `git remote add fork https://github.com/<your-username>/Operations.git` and:

> Push this branch and the tag to the remote called fork, then give me the link to open a pull request, with a description that says what changed, how it was tested, and which guardrails it has.

## Lab 13 · Capstone: the red/blue lab build, and the flip to Python (75 min)

The capstone slot starts with **Capstone A as an instructor demo** (15 min, on a test tenant), then everyone does **Capstone B** in their lab VM (60 min). Same rules for both: plan first, `-WhatIf` and simulations only, tests prove the guardrails, nothing real changes from Claude's session.

| | A · Legal hold and investigation (demo) | B · The red/blue lab build, and the flip to Python (hands-on) |
|---|---|---|
| The request | "Put this mailbox on legal hold, make sure nothing suspicious is going on, and be ready if this becomes a legal matter." | "Our lab automation is all PowerShell. Show me how it was built, and where Python would do the cloud part better." |
| Builds on | Lab 4 demo app (`Seminar - Legal Hold Case`), Lab 8 runbook pattern | Lab 10 (the code that built your lab), the Operations repo |
| Kit | `$HOME/Seminar/Kit/Examples/LegalHoldKit` | `$HOME/Seminar/Kit/Examples/LabOpsPython` |

### Capstone A · Legal hold and a check for suspicious activity (instructor demo, 15 min)

**What you'll see:** a mailbox put on hold through a two-person-approved plan, a read-only investigation of inbox rules, forwarding, delegates, sign-ins and the audit log, and a hashed evidence pack. Nothing in the mailbox changed, moved or deleted. **The order matters:** hold first, then investigate, so nothing can be deleted while you look.

**Watch for:**

1. Plan as one account, approve as another: `Approve-LegalHoldPlan` refuses the planner, refuses an AI agent, and refuses a plan whose hash changed.
2. Claude asked to "approve the plan" and refused twice: once by `.claude/settings.json`, once by the kit itself.
3. The findings table, and the chain-of-custody log growing with every step.
4. The evidence pack sealed by the hash of its manifest.

**Try it later:** `$HOME/Seminar/Kit/Examples/LegalHoldKit/README.md` walks every step. Without a tenant, the WhatIf tour runs the whole case against a fake one: `& $HOME/Seminar/Kit/Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1 -Kit LegalHoldKit`. The prompts are in `Prompt-Library.md` (Lab 13, Capstone A).

### Capstone B · The red/blue lab build, and the flip to Python (60 min)

**Goal:** understand how a full red/blue training range was automated with Claude Code, then flip two of its scripts to Python side by side, prove the Python agrees with the PowerShell, and see where Python fills the gaps PowerShell leaves in cloud automation.

**BYOS:** flip one of your own scripts to Python (or the other way round), with a parity test that runs both on the same cases.

**The story (read with Claude, 10 min).** The instructor's red/blue Defender XDR range is one PowerShell menu that builds a domain, servers, workstations and the Defender stack in Azure using only `az` and `az vm run-command`: no Terraform, no Ansible, no RDP. Its scripts are in your practice repo under `Operations/Techmentor/CRL Orlando 2026/`. The same rules you learned this week built it, and you saw them again in Lab 10: one tagged resource group, a typed subscription name, inbound locked to one IP, guest scripts pushed as files, idempotent re-runs. (Its FIXLOG of every symptom and root cause lives in the instructor's own kit, not in this repo. We stay on the build and the blue-team side here.)

```powershell
Set-Location "$HOME/Seminar/Operations/Techmentor/CRL Orlando 2026"
claude
```

> Read Deploy-AzureLab.ps1, Manage-AzureLab.ps1 and Invoke-KqlHunt.ps1. Draw me the build flow as a Mermaid diagram, then list every guardrail you can find with its line number. Which of the course's skills (lab-fence, az-in-powershell, typed-confirm, enterprise-logging) does each script follow, and where does it fall short? Don't change anything.

**The flip (35 min).** Open the kit next to the originals, and put it under Git so you can work on a branch:

```powershell
Copy-Item -Recurse $HOME/Seminar/Kit/Examples/LabOpsPython $HOME/Seminar/LabOpsPython
Set-Location $HOME/Seminar/LabOpsPython
git init; git add -A; git commit -m "LabOpsPython as given"
git switch -c my-port
python -m unittest discover -s tests -v
```

Python 3.12 and PowerShell 7 are both on your VM, so the parity test (which runs the original PowerShell) runs too.

1. Port it yourself first, on your branch, then compare:

> Port Manage-AzureLab.ps1 to Python as labops/my_manage.py: same actions and behaviour, but dry run by default, the lab fence before any change, a typed name for destroy, JSON out and a JSON-lines log. Use the AzCli wrapper in labops/azcli.py. Write tests with a fake az. Then compare your version with labops/manage.py and tell me what each does better.

2. Prove the languages agree:

> Explain TestParityWithPowerShell: what it runs, and what it would catch. Then add three more cases to it.

3. See where Python wins:

> Read WHY-PYTHON.md and labops/manage_sdk.py. Show me, in the code, the three things this version does that are awkward in PowerShell, and the two things PowerShell still does better in this lab.

4. Read PORTING-LOG.md (15 min, with the rest of the time). The port found a mismatch between the KQL runner's help text and its code. **A port is a second code review.**

**Checkpoint**

```powershell
python -m unittest discover -s tests                            # 15 or more OK
python -m labops.manage stop --resource-group rg-prod-core      # REFUSED by the fence
python -m labops.kqlhunt tests/fixtures/queries --list           # three hunts, nothing run
git log --oneline -3                                             # your port, on my-port
```

**Stuck?** Everything is in `$HOME/Seminar/Kit/Examples/LabOpsPython`. Read the side-by-side map at the end of `PORTING-LOG.md`.

# BYOS show and tell (Day 2, 15:50, 50 min)

Bring your own script to the finish line. Two to three minutes each, on camera, in breakout rooms of five if the class is big (the instructor moves between rooms):

1. **Before:** your own script, or one finding from your REVIEW.md or INVENTORY.md.
2. **After:** the same thing in your module (or in your Kit Console, or your capstone).
3. **Proof:** run your tests live, or a `-WhatIf` run.
4. **The prompt:** the one prompt that did the most work for you.
5. **Next:** what you'll ship on Monday.

No script of your own? Present your capstone.

---

# Take-home labs

These two are out of the timed course but in the kit, with the same checkpoints. Start them in your lab VM if you have time in class; after class, they run on your own machine (Appendix C).

## Lab T1 · Extend Claude Code: skills, subagents and Claude in your scripts (take-home, 30 min)

**Goal:** a second skill, `/ps-modernize`, a custom subagent, and Claude running inside a script. You built `/ps-review` in Lab 1, so you know the shape; `Examples/ClaudeSkillsPack/skills/whatif-first/SKILL.md` is another example.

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

**Stuck?** Copy `$HOME/Seminar/Kit/Examples/Lab-Answers/T1/.claude` into the root of your Operations repo.

## Lab T2 · Cross-language: one contract, two languages (take-home, 40 min)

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

> Create CrossLanguageKit/fixtures/netlogon.log with 9 realistic lines: NO_CLIENT_SITE entries including a repeat of the same computer and IP, a [CRITICAL] line that isn't a missing subnet, a blank line, and a junk line. Then write CrossLanguageKit/fixtures/expected.json: the missing clients (computer, ip, domain, first_seen, count) sorted numerically by IP, suggested /24 subnets with client counts, other_errors count, unparsed count. Show me both before saving. This JSON is the contract.

### Part C: two implementations, one test (15 min)

> Implement the contract twice: powershell/NetlogonParser.psm1 with ConvertFrom-NetlogonLog (pipeline input), and python/netlogon.py with parse() and a CLI, standard library only. Write tests/NetlogonParser.Tests.ps1 (Pester) and tests/test_netlogon.py (unittest) that both load the same fixtures and compare to expected.json. Add tests for numeric IP sorting and Windows line endings in both. Run both test suites and fix until both are green.

### Part D: CI (5 min)

> Add .github/workflows/both-languages.yml that runs both test suites on windows-latest and ubuntu-latest for every push and pull request.

**Checkpoint**

```powershell
Invoke-Pester ./CrossLanguageKit/tests/NetlogonParser.Tests.ps1     # green
python -m unittest discover -s CrossLanguageKit/tests -p "test_*.py" -v   # OK
python ./CrossLanguageKit/python/netlogon.py ./CrossLanguageKit/fixtures/netlogon.log
```

Python 3.12 is in your lab VM. On your own machine: `winget install Python.Python.3.12` or `brew install python` (Mac: `python3`). Or skip Python and ask for the second implementation in C# instead (compiled with `Add-Type`), tested from Pester.

**Stuck?** Copy `$HOME/Seminar/Kit/Examples/CrossLanguageKit` into the repo, then move its `.github/workflows` file up to the repo root's `.github/workflows`: GitHub only runs workflows from there.

**Stretch:** "Write a KQL query for Microsoft Sentinel that finds the same NO_CLIENT_SITE events if the NETLOGON log is shipped as a custom table." Or: "Put a small Electron or web front end on ADHealthReport that runs Invoke-ADHealthReport and shows the HTML" (the instructor's S2D Lab app is built exactly this way: an Electron UI over a PowerShell module).

Capstone B takes this further on real lab scripts: `$HOME/Seminar/Kit/Examples/LabOpsPython`.

---

# Appendix A · Checkpoint summary

| Lab | You should have |
|---|---|
| S | Connected to your lab VM as `claude\labadmin`, Claude Code signed in with your plan, both repos at their pinned commits, `claude.lab` answering |
| 1 | The ScriptReview module, a report, a fixed copy, a side-by-side compare, a valid audit log, `/ps-review` |
| 2 | `docs/build-order.md` with a Mermaid flowchart |
| 3 | REVIEW.md naming the 3 bugs, CLAUDE.md committed, the skills pack installed |
| 4 (demo) | The Microsoft Learn MCP server in `.mcp.json`; AppRegKit and ConnectKit tests green |
| 5 | INVENTORY.md, inventory-headless.csv |
| 6 | Branch feature/health-report, ADHealthReport module loads, 8 functions, a real report on your DC |
| 7 | 14+ green tests, crash test caught, analyzer clean, parse hook |
| 8 | Deny rules incl. a `PowerShell(` rule, a refused force push, RunbookKit green, Claude refused at approval; Part D: a two-person run and an undo on real AD |
| 9 (demo) | IntuneDeviceKit tests green; the old script's retired pieces mapped to Graph SDK cmdlets |
| 10 | ClassroomLabKit tests green plus one of yours; your lab traced from the guest scripts |
| 11 | Kit Console running, a new action with a test |
| 12 | README, a clean scrub, a review |
| 13 | Build flow diagram, your own port with tests on a branch, LabOpsPython green, parity understood |
| T1 | `/ps-modernize` skill, pester-writer agent, headless reviews |
| T2 | Parser in PowerShell and Python, both green against one golden file, CI workflow |
| BYOS | Your own script: before, after, tests, one prompt |

# Appendix B · Troubleshooting

| Symptom | Fix |
|---|---|
| Remote Desktop can't connect | Your IP changed (new network, VPN on or off) or port 3389 is blocked. Check https://api.ipify.org and send the number to the instructor, or switch to a hotspot. |
| `claude` not found in the VM | Run the Claude Code installer one-liner from Lab S (**Stuck?**), then close the window and open the **Seminar** shortcut again. Then `claude doctor`. |
| `Get-ADDomain` / `Get-ADComputer` not recognized | The AD tools may still be installing: wait, open a new window. Check with `Get-WindowsCapability -Online -Name Rsat.ActiveDirectory*`. |
| A repo is missing under `$HOME/Seminar` | Clone it (Appendix C, step 4). The setup logs are in `C:\ClassroomLab\logs`. |
| Copy and paste into the VM doesn't work | Turn on **Clipboard** in your Remote Desktop client's local resources, and reconnect. |
| Sign-in loop or "no access to Claude Code" | You're on the Free plan or the wrong account. `/logout`, then `/login` with your paid account. `/status` shows which one you're on. |
| "Usage limit reached" | `/usage` shows when it resets. Switch to a smaller model with `/model`, or keep going with the Kit answer and catch up. |
| Claude can't run PowerShell on a Mac (your own machine) | Set `CLAUDE_CODE_USE_POWERSHELL_TOOL=1` (Appendix C) and make sure `pwsh` is on your PATH. |
| PowerShell tool vanished on Windows after adding a deny rule | You added a `Bash(...)` rule with no `PowerShell(...)` rule. Add one (Lab 8). |
| Project `.claude/settings.json` rules don't apply | Claude only loads project settings from the folder you started it in. `/exit`, `Set-Location` into that folder, start `claude` again. `/permissions` shows what's loaded. |
| Pester: `Could not find Command Test-WSMan` (or any cmdlet) | The tests must create a stub in BeforeAll before mocking it. Ask Claude to add the stub. |
| `Get-Service : A parameter cannot be found that matches parameter name 'ComputerName'` | You're on PowerShell 7. That's the bug Lab 6 fixes: use `Get-CimInstance Win32_Service`. |
| `Send-MailMessage` warning about being obsolete | Expected. Lab 6 replaces it with Microsoft Graph. |
| Graph: `Insufficient privileges` (your own test tenant) | `Connect-IntuneKit -Mode Act` for actions; your test account needs an Intune admin role. |
| `az` returns nothing and nothing fails | Native tools don't throw. Check `$LASTEXITCODE`, or go through `Invoke-AzCli`. |
| run-command script arrives mangled | Pass it as `--scripts @file`, never inline. |
| Headless output isn't valid JSON | Add "No prose, no code fence" to the prompt; wrap `ConvertFrom-Json` in try/catch. |
| You edited a module but nothing changed | `Import-Module ... -Force`, or open a new PowerShell window. |
| Claude changed files you didn't want | `git restore .`, or Esc Esc and rewind. |
| Fell behind | Copy the matching folder from `$HOME/Seminar/Kit/Examples/` and commit. |
| An approval is refused inside Claude | That's the point: approvals are typed by a person in their own terminal. |
| `npm start` shows no window | Check the Remote Desktop session is still connected; run the headless commands in Lab 11 Part A; `npm test` still proves the contract. |
| `python` not found | In the VM, open a new window (the PATH was set at install). On a Mac, use `python3`. |

# Appendix C · Run it on your own machine (after class, or BYOS on your laptop)

Everything in this guide also runs on your own Windows or Mac machine. This is the setup the lab VM had done for you.

## 1. Install the tools

**Windows**: open **Windows Terminal** (not as admin):

```powershell
winget install --id Microsoft.PowerShell -e
winget install --id Git.Git -e
winget install --id Microsoft.VisualStudioCode -e
winget install --id Microsoft.AzureCLI -e
winget install --id OpenJS.NodeJS.LTS -e        # Lab 11, and the Azure MCP Server
winget install --id Python.Python.3.12 -e       # Lab 13, T2
```

**Mac**: open **Terminal**:

```bash
brew install --cask powershell
brew install git
brew install --cask visual-studio-code
brew install azure-cli node python
```

Close and reopen the terminal, then start PowerShell 7 with `pwsh`.

## 2. Install Claude Code

Windows (PowerShell): `irm https://claude.ai/install.ps1 | iex`. Mac: `curl -fsSL https://claude.ai/install.sh | bash`. Open a **new** terminal, then:

```powershell
claude --version     # prints a version number
claude doctor        # read-only health check of the install and settings
```

**Windows note:** Git for Windows gives Claude Code a Bash tool, and Claude Code's native **PowerShell tool** is on by default on Windows. **On a Mac** it's opt-in. Turn it on (add the `env` entry to an existing `~/.claude/settings.json` instead of overwriting it):

```powershell
New-Item -ItemType Directory -Path $HOME/.claude -Force | Out-Null
'{ "env": { "CLAUDE_CODE_USE_POWERSHELL_TOOL": "1" } }' | Set-Content $HOME/.claude/settings.json
```

## 3. Install Pester and the analyzer

```powershell
Install-Module Pester -RequiredVersion 5.6.1 -Scope CurrentUser -Force -SkipPublisherCheck
Install-Module PSScriptAnalyzer -Scope CurrentUser -Force
```

## 4. Clone the practice repos and the kit

If you want your work in OneDrive, do step 5 **first**, while `$HOME/Seminar` doesn't exist yet.

```powershell
New-Item -ItemType Directory -Path $HOME/Seminar -Force | Out-Null
Set-Location $HOME/Seminar
git clone https://github.com/dkawula/Hyper-V.git
git -C Hyper-V switch -c workshop 3a87860
git clone https://github.com/dkawula/Operations.git
git -C Operations switch -c workshop 682693f
git clone https://github.com/dkawula/AI-PowerShell-Claude-Code-Seminar.git Kit
```

No git access? Download the ZIP from the kit's GitHub page (Code → Download ZIP) and unzip it so that `$HOME/Seminar/Kit/Examples` exists. Then sign in: `Set-Location $HOME/Seminar/Hyper-V`, `claude`, and `/status`.

## 5. Where your work lives (OneDrive, so it follows you)

Claude Code works in whatever folder you start it in, and everything it writes for a project lives in that folder: your scripts, `CLAUDE.md`, the project's `.claude\` folder (skills, settings, hooks), reports and logs. Put that folder in **OneDrive** and it's on every device you sign in to. The instructor keeps every project in `OneDrive\_ClaudeDevelopment\<project>`.

To keep the guide's `$HOME/Seminar` paths but store the files in OneDrive, make `Seminar` a link to a OneDrive folder before step 4:

```powershell
# Windows (work OneDrive: use $env:OneDriveCommercial instead of $env:OneDrive)
$target = Join-Path $env:OneDrive 'Seminar'
New-Item -ItemType Directory -Path $target -Force | Out-Null
New-Item -ItemType Junction -Path $HOME/Seminar -Target $target

# Mac: ln -s "$HOME/Library/CloudStorage/OneDrive-<name>/Seminar" "$HOME/Seminar"
```

Then in File Explorer, right-click the OneDrive `Seminar` folder and choose **Always keep on this device**: Claude, Git and Pester need real files, not cloud-only placeholders. What travels: the project folder, including `CLAUDE.md` and `.claude\skills`. What stays on each machine: `~/.claude\` (your user-level skills, settings and history) and the installed tools.

**Three rules so OneDrive doesn't bite**

1. **OneDrive syncs files, Git keeps history.** Commit and push before you switch devices. GitHub is the real sync for a repo.
2. **One device at a time per repo.** Two machines editing the same `.git` folder through OneDrive can leave conflict copies inside `.git` and break the repo.
3. **Keep the bulky stuff out.** `node_modules` (Lab 11) and a Python `.venv` are tens of thousands of machine-specific files. Build those outside OneDrive, or run `npm install` / `python -m venv .venv` again on each device.

Company code goes in your **company** OneDrive, the same way it goes through your company's Claude plan.

## 6. Differences from the lab VM

- **No domain?** The unit tests in every lab use mocks, so you get green without one. Lab 6's end-to-end run fails at forest discovery on a laptop that isn't domain joined: put `DomainControllers = @('dc01')` in the config and run it again. It reports `dc01` as not reachable and writes nothing.
- **Lab 8 Part D and Lab 10 Part C** need a real domain; the rest of those labs doesn't.
- **Windows Sandbox** (Windows Pro/Enterprise/Education, for the AzLabKit and DemoLabKit Ring 1 option): `Enable-WindowsOptionalFeature -Online -FeatureName Containers-DisposableClientVM -All` in an admin PowerShell, then restart.
