# Claude Skills Pack: level up your Claude Code

These are the working rules I teach Claude Code on every job. Each one was learned the
hard way on real infrastructure projects. Install them and your Claude Code starts
where mine is today, instead of where it was on day one.

## What is in the box

| Item | What it is | Where it goes |
|---|---|---|
| `CLAUDE.md` | My standing instructions: who we are, the safety rules, how to work, code style | `~/.claude/CLAUDE.md` (all projects) or a repo root |
| `skills/<name>/SKILL.md` | Twenty skills. Claude reads each one's description and loads the full instructions when the task fits | `~/.claude/skills/` or `<repo>/.claude/skills/` |
| `settings/settings.json` | Deny rules so Claude cannot delete, unlock or peer anything in Azure, or read your credentials | `~/.claude/settings.json` or `<repo>/.claude/settings.json` |
| `Install-ClaudeSkillsPack.ps1` | Copies all of the above. Supports `-WhatIf`, never overwrites without `-Force` | run it from this folder |

## Install (2 minutes)

```powershell
cd $HOME/Seminar/Kit/Examples/ClaudeSkillsPack
./Install-ClaudeSkillsPack.ps1 -Scope User -IncludeClaudeMd -WhatIf   # look first
./Install-ClaudeSkillsPack.ps1 -Scope User -IncludeClaudeMd           # then do it
```

Already have a `CLAUDE.md` or `settings.json`? The installer skips it. Open both
files side by side and ask Claude: *"Merge the seminar CLAUDE.md into mine. Keep my
rules where they conflict and show me the diff."*

Check it worked: start a new `claude` session and ask **"Which skills do you have?"**
You should see the twenty names below.

## The twenty skills: what I want Claude Code to do

Walk through these tables with the class. For each row, read the rule, tell the story,
then run the "Try it" prompt. Every SKILL.md has a section called **What I want Claude
Code to do** with numbered steps you can read out word for word.

### 1. How we work together

| Skill | What I want Claude Code to do | Why (the story) | Try it |
|---|---|---|---|
| `prompt-pattern` | Turn my short request into goal, context, shape, guardrails, checkpoint. Read before writing. Refine, don't restart | A weak prompt gets a confident wrong answer. A strong one gets the job done the first time | "fix my script" (watch it ask the right question) |
| `fixlog` | Every fix gets Symptom → Root cause → Fix → Check, newest first | The FIXLOG became the book chapter on how the lab was built | "That fixed it, thanks" (watch it log) |
| `house-diagrams` | Original SVG/PNG diagrams in one style, colours that always mean the same thing | People remember the picture, not the bullet list | "Explain this deployment flow" |

### 2. How we build

| Skill | What I want Claude Code to do | Why (the story) | Try it |
|---|---|---|---|
| `ps-framework` | Module, config, logging, prereqs, menu + -Action, tests, the same bones every time | Every one-off script we ever wrote grew into a framework anyway, just badly | "Start a new tool that reports on Hyper-V hosts" |
| `living-off-the-land` | Pure PowerShell and built-ins first. Ask before adding a module or tool | A whole multi-forest lab was rebuilt with az and PowerShell only: no Terraform, no Ansible | "What do I need to install to do this?" |
| `menu-and-headless` | A guided numbered menu for people and `-Action` JSON mode for front ends, same functions. Defaults in brackets, validation loops, B/Q, colours with meaning | Admins want a menu; front ends and schedulers need no prompts. One codebase serves both | "Add a menu to this kit" |
| `prereq-check` | One prerequisite map, a clear table, install only what's missing and only with consent | "It works on my machine" dies on day one of every class | "Check this kit's prerequisites" |
| `enterprise-logging` | JSON-lines log with runId, operator, target, result; transcript per run; logs even under -WhatIf; never secrets; summary at the end | When something breaks at 2am, the log is the only witness | "Add logging to this module" |
| `electron-front-end` | Electron buttons call the kit's `-Action` mode, show the JSON, WhatIf on by default | The front end never holds logic, so the scripts stay testable | "Give this kit a desktop app" |
| `az-in-powershell` | One az wrapper that checks `$LASTEXITCODE`, idempotent builds, guest scripts sent as files | `az` failed and the script printed "done". A 40 KB script overflowed the command line and looked like a DNS fault | "Deploy two VMs with az from PowerShell" |
| `entra-app-as-code` | App registrations from a config file, least privilege, certificates not secrets, no portal | Portal clicks cannot be reviewed, repeated or rolled back | "I need a script that reads Intune devices every night" |

### 3. How we stay safe

| Skill | What I want Claude Code to do | Why (the story) | Try it |
|---|---|---|---|
| `whatif-first` | Every change step supports `-WhatIf`. Prove it with a simulated run. Never run it live; hand me the command | Testing on the real tenant is how outages start | "Add a function that disables stale computer accounts" |
| `test-rings` | Mocks → simulated WhatIf → Sandbox → Hyper-V checkpoint → throwaway Azure RG → production (me only) | Each ring catches a different class of mistake for almost no cost | "How should we test this change?" |
| `lab-fence` | Azure work stays in one tagged lab resource group and its own unpeered VNet. Typed subscription name before deploy | A cached login once pointed at a customer's subscription. The typed-name gate stopped the build | "Build me a test VM in Azure" |
| `typed-confirm` | List what will be affected, then make the operator type the target's name. Claude never types it | A Y/N prompt gets answered on autopilot. Typing the name makes you read it | "Add a destroy option" |
| `isolated-credentials` | Alternate identities get their own `AZURE_CONFIG_DIR`; secrets in a per-user folder outside the repo; random lab passwords; a remove step | A demo service principal must never touch your real sign-in | "Make a service principal for this lab" |
| `approval-runbook` | Plan (read-only, hashed) → second-person approval → apply → append-only log | Sensitive work like a legal hold must show who decided what, and Claude is never the approver | "Put a hold on this mailbox" |
| `ps-validate` | After every edit: parse check, tests, then scan for the bugs a parse check misses | `$pid = ...` passed the parse check and crashed live | "Fix the bug in this script" |
| `pester-lock-in` | Pin today's behaviour with Pester and mocks before touching old code. Never weaken a test | Tests caught two real bugs in our own app-registration kit before class | "Modernize this old script" (BYOS) |
| `public-repo-scrub` | Publish a separate scrubbed copy, scan it, then re-test from a fresh clone | Lab passwords once reached a public repo from the working folder | "Get this ready for GitHub" |

## How a skill works (show this on screen)

```markdown
---
name: whatif-first
description: Use before writing or running any PowerShell that changes ...
---
# WhatIf first, never live
## What I want Claude Code to do
1. ...
```

- Claude always sees the **name and description**. Write the description as *when to
  use it*, because that is how Claude decides.
- Claude reads the **body** only when the task fits, so a skill can be long without
  costing anything on unrelated work.
- `CLAUDE.md` is always loaded. Keep it short: rules that apply to everything, with
  pointers to the skills.
- `settings.json` deny rules are enforced by Claude Code itself. A skill asks; a deny
  rule blocks.

## Make your own (the last 10 minutes)

1. Think of the last time Claude did something you had to correct.
2. Ask Claude: *"Write a skill so you never do that again. Name it, describe when to
   use it, and list what I want you to do as numbered steps, plus how I know it is done."*
3. Save it as `~/.claude/skills/<name>/SKILL.md`, start a new session, and repeat the task.

## Tests

`tests/ClaudeSkillsPack.Tests.ps1` (6 tests, covering all 20 skills) checks every skill's front matter, that the
settings file denies deletes and peering, that nothing in the pack holds a real email,
ID or token, and that the installer writes nothing under `-WhatIf`.
