---
title: "Prompting Cheat Sheet"
subtitle: "AI-Powered PowerShell and Infrastructure Automation with Claude Code · keep this open beside Claude"
---

# 1. The pattern: use it for every prompt

| Step | Ask yourself | Example words |
|----|--------|----------|
| **Goal** | What do I want at the end, in one sentence? | "Goal: this script runs on PowerShell 7 with no errors." |
| **Context** | What can't Claude know? What it's for, where it runs, who uses it, what good looks like | "It runs weekly from a jump box against 6 DCs. The help desk reads the output." |
| **Shape** | What form do I want back? | "Answer as a table: finding, line, severity, fix." / "Show me a diff." |
| **Guardrails** | What must it NOT do? | "Read-only. Don't edit anything until I say go." / "-WhatIf only." |
| **Checkpoint** | How will I know it's right? | "Done when the parse check is clean and Pester passes." |
| **Refine** | It's wrong. What exactly, and why? | "Row 3 is wrong: that variable is set on line 40. Recheck and redo the table." |

**Rule of thumb:** if a colleague would ask you a question before starting, put the answer in the prompt.

# 2. Weak vs strong

| Weak (Claude guesses) | Strong (Claude knows) |
|----|------------|
| fix my script | Review `Weekly-Health-Report.ps1` for a team taking it over. It runs weekly against 6 DCs on PowerShell 7. Output a table: finding, line, severity, fix. Look for retired cmdlets, secrets in code and missing error handling. Don't edit anything. |
| write tests | Write Pester 5 tests for `Get-StaleComputer`. Mock `Get-ADComputer`; no real AD calls. Cover: none stale, some stale, AD unreachable. Run them and show me the result. |
| make it better | Turn this script into a module: Public/Private folders, a .psd1 config for every hard-coded value, `-WhatIf` on anything that changes state, JSON logging. Keep behaviour the same. Small steps, run the tests after each. |
| connect to Graph | Sign in with our 'Admin Scripts' app (delegated, MFA, read scopes only). Log who and when, never the token. Show me the scopes on the token afterwards. |
| build me a lab in Azure | Plan a 2-VM lab in `rg-seminar-lab` inside its own VNet 10.250.0.0/16, never peered. Show the az commands as `-WhatIf` output first. I'll run it. |

# 3. Starter prompts by job (swap in your own file names)

| Job | Type this |
|----|------------|
| **Explain** | Explain `<file>` to an engineer who has never seen it: what it does, what it touches, what could break. 10 lines. No edits. |
| **Audit a library** | Inventory every .ps1 in this folder. Table: file, purpose, modules used, retired cmdlets, hard-coded secrets/paths, risk (H/M/L). Read-only. |
| **Plan first** | Before you write code: list the steps, the files you'll touch, and what you will NOT touch. Wait for my OK. *(or press Shift+Tab into plan mode)* |
| **Modernize** | Pin today's behaviour with Pester first. Then refactor `<file>` into a module in small steps, running tests after each. Never weaken a test. |
| **Test (agentic)** | Write the tests, run them, fix the code until they pass, then break the main guardrail on purpose and show me a test catching it. |
| **Guardrail** | Add `SupportsShouldProcess` to every function that changes something and show me a `-WhatIf` run against stubbed AD/Graph/az. |
| **Runbook** | Split this into Plan (read-only, hashed plan file) → second-person Approve → Apply → append-only log. You can never approve. |
| **Connect** | Use our app registration, least privilege, certificate for app-only. Grep the repo for tokens and secrets before you finish. |
| **Debug** | Here is the exact error and the command I ran: `<paste>`. Find the root cause before you change anything. Explain it in 3 lines, then fix. |
| **Front end** | Build an Electron window whose buttons call `<Kit>.ps1 -Action <Name> -OutputFormat Json` and show the result as a table. WhatIf on by default. |
| **Flip language** | Port `<file>` to Python with the same inputs and the same JSON output. Write one test that runs both and compares the results. |
| **Ship** | Make a scrubbed copy for GitHub: no emails, tenant IDs, customer names or logs. Scan it and show me every hit. Add a README and LICENSE. |
| **Review** | Review this diff as a senior PowerShell engineer: bugs first, then safety, then style. Don't fix; list. |

# 4. Phrases that keep you safe

- "Read-only until I say go."
- "Show me the diff before you save."
- "Use `-WhatIf` and stubs. Don't run anything against a real server, tenant or subscription."
- "Only touch files in `<folder>`."
- "Stay inside `rg-seminar-lab`. If anything is outside it, stop and tell me."
- "If you're guessing, say so."
- "What did you test, and what could you NOT test?"

# 5. Phrases that steer

- "Smaller step. Just the first function."
- "Stop. That's wrong because `<reason>`. Go back to the last version that passed."
- "Explain why before you change it."
- "Give me two options with the trade-offs, then recommend one."
- "Keep my style: approved verbs, full parameter names, no aliases."
- "Now do the same for the other three files."

# 6. Keys and commands

| Press or type | What it does |
|------|----------|
| **Shift+Tab** | Cycle permission modes: ask, accept edits, plan, auto |
| **Esc** · **Esc Esc** | Stop Claude now · rewind to an earlier point |
| **@file** | Point Claude at a file or folder |
| **/clear** · **/compact** | Start fresh · summarize the conversation to free space |
| **/context** · **/usage** | What's filling the context window · what's left on your plan |
| **/rewind** | Undo Claude's edits back to a checkpoint |
| **/init** | Draft a CLAUDE.md for this repo |
| **/permissions** · **/agents** · **/mcp** | See rules, subagents and connected tools |
| `claude -p "<prompt>"` | Run one prompt headless from a script |
| `claude -c` | Continue the last conversation in this folder |

# 7. Red flags: stop and re-prompt when you see these

- It says "done" but didn't show you a test run or a checkpoint.
- It edited files you didn't mention.
- It deleted, skipped or loosened a test to get green.
- It wants to run something against a real tenant, subscription or server.
- It invented a cmdlet, parameter or Graph permission. Ask: "Show me the doc for that."
- The answer is long and confident but you can't check any of it. Ask for a table.

# 8. Make it stick

- Put rules you repeat into **CLAUDE.md** (always loaded).
- Put how-you-work procedures into **skills** (`Examples/ClaudeSkillsPack`, loaded when the task fits).
- Put hard limits into **settings.json** deny rules (enforced, not requested).
