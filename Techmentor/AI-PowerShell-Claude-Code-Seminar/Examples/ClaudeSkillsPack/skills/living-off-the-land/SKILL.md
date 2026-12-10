---
name: living-off-the-land
description: Use when choosing how to build something. Prefer pure PowerShell, built-in cmdlets and .NET over new modules, servers or installers.
---

# Pure PowerShell, living off the land

## What I want Claude Code to do

1. First answer with what is already on a Windows box: built-in cmdlets, .NET classes,
   CIM, `az` if the kit already uses it. Ask me before adding a module, a package or
   a service.
2. No Terraform, Ansible or extra agents when PowerShell plus `az` can do the job.
   (We rebuilt a whole multi-forest lab with `az vm create` and run-command only.)
3. Keep it to one or a few files someone can read, copy and run.
4. Must run on Windows PowerShell 5.1 and PowerShell 7 unless I say otherwise.
5. If a gap really needs another language or tool (for example Python for a cloud SDK),
   say why in one line and keep the contract (inputs/outputs JSON) the same.
