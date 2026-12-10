---
title: "Bring Your Own Script (BYOS)"
subtitle: "AI-Powered PowerShell and Infrastructure Automation with Claude Code · December 10–11, 2026"
---

# Bring your own script

The practice repos are there so everyone can follow along. The real payoff is your own code. Every lab in this seminar has a **BYOS** option: do the same lab on a script from your job, and get help from the instructor while you do it.

You can switch between the practice repo and your own script at any lab. Many people follow the practice repo on Day 1 to learn the habits, then switch to their own scripts on Day 2.

## On Day 1, at a break (20 minutes; nothing is needed before class)

1. **Pick 1 to 3 scripts.** Good choices: a script you run every week, one you're scared to change, one that signs in to Azure or Microsoft 365, or a build script for a lab or server.
2. **Check you're allowed.** Company code goes through your **company's** Claude plan (Team or Enterprise), and only if your company allows AI tools on its code. Not sure? Bring your own *problem* instead: describe it, and work it in the practice repo.
3. **Scrub it.** Take out passwords, keys, tokens, tenant and subscription IDs, customer names, real server names and IP addresses. Replace them with obvious placeholders (`<TENANT-ID>`, `SERVER01`, `10.0.0.10`). Claude can help (Lab 12's scrub prompt works on any folder), but do a first pass yourself.
4. **Put it in a git repo.** `git init` in a new folder, copy the scripts in, commit. Git is your undo button all week.
5. **Plan how it gets into your lab VM.** You do the labs in your own lab VM in Azure. Copy and paste the files through the Remote Desktop window, or push the repo to GitHub and `git clone` it in the VM. The lab VMs run in the instructor's Azure subscription, so only bring code you're allowed to share. If you can't, work on your script on your own laptop (Lab Guide Appendix C has the setup) and do the labs in the VM.
6. **Fill in the intake sheet** below and paste it into the chat whenever it's ready (by the Day 1 lunch break is ideal).

## Intake sheet (copy, fill in, paste into chat)

```text
BYOS intake
Name:
Script(s):                    (file names only)
What it does, in one line:
Where it runs:                (laptop / jump box / scheduled task / Azure Automation / pipeline)
What it touches:              (AD / Entra / Intune / Exchange / Azure / Hyper-V / VMware / files / SQL / other)
How it signs in today:        (current user / stored password / app secret / certificate / managed identity / none)
PowerShell version:           (5.1 / 7.x)
What scares you about it:
What "done" looks like on Friday:
Track:                        (Modernize / Connect / Infrastructure / Ship)
Scrubbed of secrets and names? (yes / not yet)
```

## Pick a track

| Track | For a script that... | Your labs | You leave with |
|---|---|---|---|
| **Modernize** | Works, but nobody dares touch it | 2, 3, 5, 6, 7 | A module with functions, CLAUDE.md, tests and a parse hook |
| **Connect** | Signs in to Azure, Entra, Intune or Microsoft 365 | 2, 3, 6, 7 on your script, using the Lab 4 and 9 demos as the pattern; the sign-in swap on your own test tenant after class | A plan for MFA sign-in, an isolated az profile, least-privilege scopes, no secrets |
| **Infrastructure** | Builds or changes servers, VMs, networks or labs | 8, 10, 13 | Approval-gated runs, safety rails, Ring 0 tests, a teardown |
| **Ship** | Is ready, but only lives on your laptop | 11, 12, T1 | README, CHANGELOG, review, CI, a pull request |

Labs 5 and T2 work best on the practice repo: they teach habits that are easier to learn on shared code.

## How to get help

- **During any lab:** type **BYOS** and your question in the chat. The instructor or a co-presenter takes BYOS questions in order and joins you in a breakout room, or answers in chat.
- **Share the right thing:** share your Claude Code window and the prompt you typed, not the whole script. Never share a token, password or customer name on screen.
- **Stuck for more than 5 minutes?** Copy the kit's answer for that lab, keep going, and come back to your script in the next BYOS slot.
- **Day 1 wrap (16:30):** tell us which script you'll work on overnight, if you want homework.
- **Day 2 check-in (09:00):** one line in chat: where your script is, what you need help with.

## BYOS version of every lab

| Lab | Do this on your own script |
|---|---|
| 1 | Copy your script into the Lab 1 folder and build the analyzer against it (never your only copy). Then `/ps-review` it. |
| 2 | Plan mode: function map and build-order diagram of your longest script. |
| 3 | Run the strong review prompt on your script; write a CLAUDE.md with your team's real rules; install the skills pack with `-WhatIf` first. |
| 4 (demo) | Find every sign-in in your script. Ask which of the four Lab 4 apps it should use. After class, on your own test tenant, replace it with the ConnectKit pattern: isolated profile, MFA, typed subscription, no secrets. |
| 5 | Point the subagent inventory at your own scripts folder. |
| 6 | Turn your script into a module on a branch, one function per commit. |
| 7 | Tests for that module, every server call mocked. Do the crash test: break it, prove the tests notice. |
| 8 | Red-team prompt against your own settings and add deny rules for whatever it finds. Then write a runbook handler for a job you do by hand today (stale accounts, old DNS records, departed users). |
| 9 (demo) | Ask Claude, with the Microsoft Learn MCP server, to map any AzureAD, MSOnline or raw Graph REST code in your script to Graph PowerShell SDK cmdlets with the smallest scopes. Make the change after class, on your own test tenant. |
| 10 | Ask Claude which of ClassroomLabKit's rails your own build script has (deny list, typed name, fence, /32 only, -WhatIf, typed teardown). Write a Pester test for the first one that's missing. |
| 11 | Add a headless `-Action` mode with JSON output to your module, then point the Electron starter at it. |
| 12 | Scrub, document and review the module you built. |
| 13 | Capstone B on the practice kit, or the same pattern on your own script: flip it to Python (or the other way) with a parity test that runs both on the same cases. |
| T1 | Run `/ps-modernize` on three of your scripts; turn your most common review into a skill. |
| T2 | Any parsing you own (logs, CSV, event XML): golden file first, then a second language. |

## Prompts that help with your own code

Explain it without touching it (plan mode):

> This is my script, <file>. It runs <where> to <do what>. Explain it to a new teammate: what it does step by step, what it touches, what would break first on PowerShell 7 and Windows Server 2025, and what you'd be afraid to change. Don't edit anything.

Find what's dangerous before you change anything:

> List everything in <file> that could do damage if it ran against the wrong server, tenant or subscription: deletes, wipes, disables, resets, anything without -WhatIf or a confirmation. Table: line, what it does, how to guard it.

Find secrets and names (before you share or commit):

> Scan <folder> for passwords, keys, tokens, tenant or subscription IDs, email addresses, IP addresses, server names and company names. Show every hit with file and line. Don't change anything.

Plan the modernization:

> Plan how to turn <file> into a module following CLAUDE.md, in small steps I can commit one at a time. For each step: what changes, how we'll test it, and what could break. Wait for my OK before each step.

## The rules for your own code

1. **Company plan for company code.** Your personal plan is for your personal code.
2. **Scrubbed before it's shared.** On screen, in chat, in a breakout room.
3. **Test tenant, lab subscription, lab VMs.** Never production during the seminar. The deny lists in the kits are there for a reason: copy them. The lab VMs are in the instructor's subscription: scrubbed, shareable code only.
4. **You sign in, not Claude.** Your credentials stay in your terminal.
5. **Git before every change.** If Claude breaks it, `git restore` and `/rewind` put it back.

## BYOS show and tell

Day 2, 15:50. Two to three minutes each:

1. **Before:** your script, or one finding from your review.
2. **After:** the same thing now.
3. **Proof:** your tests running, or a green CI run.
4. **The prompt:** the one that did the most work.
5. **Next:** what you'll ship on Monday.
