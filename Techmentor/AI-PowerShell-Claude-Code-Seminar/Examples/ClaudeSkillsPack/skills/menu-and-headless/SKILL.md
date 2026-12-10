---
name: menu-and-headless
description: Use when building a tool other admins will run. Give it a guided numbered menu for people and a headless -Action mode for automation and front ends, both calling the same functions.
---

# Guided menu plus headless mode

## What I want Claude Code to do

1. Put all real work in functions (a module or a functions section). The menu and
   the headless mode are thin shells over the SAME functions.
2. Guided mode (no parameters): a numbered menu grouped by job
   (1 Lifecycle, 2 Configure, 3 Status, ...), with sub-menus by letter.
   Show a status banner at the top: who is signed in, which subscription or tenant,
   which resource group, the log path.
3. Headless mode: `-Action <Name>` plus parameters, for example
   `./Kit.ps1 -Action Status -OutputFormat Json`. No prompts in headless mode:
   anything that would prompt must be a parameter, or the action fails clearly.
4. Headless output is JSON on stdout (objects, not formatted text), with a
   non-zero exit code on failure, so a front end or a scheduler can use it.
5. Every action that changes something supports `-WhatIf`, in both modes.
6. Destructive actions keep their typed confirmation (see typed-confirm). Headless
   mode needs the name passed explicitly, for example `-ConfirmName rg-seminar-lab`.
7. Remind me after an edit: a running menu does not reload code. Exit and relaunch.

## Menu prompting: how every prompt in the menu behaves

- Show the default in brackets and accept Enter for it: `Resource group [rg-seminar-lab]:`
- Validate in a loop: bad input says why and asks again. It never throws a stack trace
  at the operator.
- Offer pick lists instead of free typing when the values are known
  (subscriptions, VMs, regions): numbered, with the current one marked.
- Every menu has `B` back and `Q` quit. Ctrl+C leaves things in a clean state.
- Colours mean the same thing everywhere: green done, yellow warning or WhatIf,
  red error or destructive, cyan information.
- Ask for secrets with `Read-Host -AsSecureString` (or `Get-Credential`), never echo them.
- Remember the operator's last choices (subscription, group) in a small per-user
  settings file, and show them in the banner.
- Before anything that changes state, print a one-line plan ("Will create 2 VMs in
  rg-seminar-lab") and ask Y/N. Destructive steps use typed-confirm instead.
- Every prompt has a matching parameter, so headless mode never stops to ask.
