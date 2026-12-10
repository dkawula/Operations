---
name: pester-lock-in
description: Use before refactoring or modernizing any existing (BYOS) PowerShell. Pin current behaviour with Pester first, then change the code, then prove nothing broke.
---

# Lock in behaviour, then refactor

## What I want Claude Code to do

1. Read the script and list what it does today: inputs, outputs, side effects,
   and the bugs you can see. Do not fix anything yet.
2. Write characterization tests in Pester 5 that pin today's behaviour.
   Mock every outside call (`Mock Get-ADComputer`, `Mock Invoke-MgGraphRequest`,
   `Mock az`). No test may touch a real server, tenant or subscription.
3. Show me the tests passing against the OLD code.
4. Refactor in small steps: module layout (Public/Private, a manifest), config
   out of the code, parameters with validation, `-WhatIf`, logging, errors that throw.
5. Run the tests after every step. A failing test is a question for me, not
   something to delete or skip.
6. Crash test: break the main guardrail on purpose, show the tests catching it,
   then put it back.

## Rules

- Never skip, delete or weaken a test to get green.
- Keep a "known bugs" list in the README rather than silently changing behaviour
  I might rely on.
