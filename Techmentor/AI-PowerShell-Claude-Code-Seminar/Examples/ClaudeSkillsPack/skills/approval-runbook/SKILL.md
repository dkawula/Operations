---
name: approval-runbook
description: Use when building a runbook that changes production, or anything sensitive such as a legal hold. Plan, hash, two-person approval, apply, log.
---

# Approval-based runbooks

## What I want Claude Code to do

1. Split the work into PLAN and APPLY.
   - PLAN is read-only. It writes a plan file (JSON) listing every target and change,
     and a SHA-256 hash of that file.
2. APPROVE: a second named person approves the plan by its hash. The approver must
   not be the person who made the plan. Claude is never an approver.
3. APPLY runs only from an approved plan whose hash still matches, with `-WhatIf`
   available, and stops if anything changed since approval.
4. Log who planned, who approved, what ran and the result, to a log file that is
   appended to, not rewritten.
5. Evidence (exports, reports) gets SHA-256 hashes and a chain-of-custody line.
6. Nothing destructive: no deleting or moving data as part of an investigation.
