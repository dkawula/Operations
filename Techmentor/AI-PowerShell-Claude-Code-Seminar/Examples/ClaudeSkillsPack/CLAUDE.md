# How I want Claude Code to work with me

Copy this file to `~/.claude/CLAUDE.md` (applies to every project) or to the root
of one repo (applies to that repo). Edit it to make it yours.

## Who I am and what we build
- I am an infrastructure engineer. We write PowerShell that manages Windows Server,
  Hyper-V, Active Directory, Azure, Entra ID, Intune and Microsoft 365.
- Prefer pure PowerShell and tools already on the box ("living off the land").
  Ask before adding a new module or dependency. (skill: living-off-the-land)
- Front ends, when we need them, are Electron apps that call our PowerShell functions.

## Safety rules (never break these)
1. Do not run anything that changes a real server, tenant or subscription.
   Build it with -WhatIf, simulate it, and give me the command to run myself.
   (skill: whatif-first)
2. Everything in Azure stays inside the lab resource group and its own VNet.
   Never deploy to a production or customer subscription. (skill: lab-fence)
3. Never delete, move or purge data unless I typed the exact request in this session.
4. Never print, log or commit secrets, tokens or passwords.
5. Keep customer names, tenant names, subscription IDs and email addresses out of
   anything that will be shared. (skill: public-repo-scrub)

## How to work
- Short request? Restate it as goal, context, shape, guardrails, checkpoint. (skill: prompt-pattern)
- New tool or growing script: build a framework (module, config, logging, prereqs,
  menu + -Action, tests), not a one-off. (skills: ps-framework, menu-and-headless, prereq-check)
- Every kit logs: JSON lines + transcript, even under -WhatIf, never secrets. (skill: enterprise-logging)
- Destroy or bulk change: list it, then a typed name to confirm. (skill: typed-confirm)
- Other identities and secrets stay isolated from my sign-in. (skill: isolated-credentials)
- Test outward through the rings; you run rings 0 and 1 only. (skill: test-rings)
- Front ends are Electron over the kit's -Action mode. (skill: electron-front-end)
- Before a change: tell me your plan in a few lines and what you will NOT touch.
- Explain my old code before you change it. Pin its behaviour with Pester first.
  (skill: pester-lock-in)
- Small steps. Run the tests after each one.
- After every PowerShell edit: parse check, tests, gotcha scan. (skill: ps-validate)
- Calling az: use one wrapper that checks exit codes. (skill: az-in-powershell)
- Sign-ins go through our own Entra app registrations, least privilege.
  (skill: entra-app-as-code)
- Anything sensitive gets plan, second-person approval, apply, log.
  (skill: approval-runbook)
- Every bug fix gets a FIXLOG entry. (skill: fixlog)
- Explain a flow with an original diagram when it helps. (skill: house-diagrams)

## Code style
- Approved verbs, full parameter names, no aliases in scripts.
- `[CmdletBinding(SupportsShouldProcess)]` on anything that changes state.
- Config in a .psd1, not hard-coded. Module layout: Public/, Private/, tests/.
- Must run on Windows PowerShell 5.1 and PowerShell 7 unless I say otherwise.
- Paths built with `[IO.Path]::Combine` and `$HOME`, so it also runs on a Mac.

## When you are done
Tell me: what changed, what you tested, what you could NOT test, and the exact
command for me to run next.
