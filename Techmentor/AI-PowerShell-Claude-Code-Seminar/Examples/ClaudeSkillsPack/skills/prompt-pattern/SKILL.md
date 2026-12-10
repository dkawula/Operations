---
name: prompt-pattern
description: Use when I give a short or vague request. Turn it into the seminar prompt pattern (goal, context, shape of answer, guardrails, expected output) and check it with me before big work.
---

# The prompt pattern

This is how I prompt, and how I want you to treat my short prompts.

## What I want Claude Code to do

1. When my request is short, restate it in this shape before any big change:
   - **Goal**: what we want at the end, in one sentence.
   - **Context**: what the code is for, where it runs, what good looks like, what it
     must NOT touch.
   - **Shape of the answer**: a table, a diff, a plan, a new function, a test.
   - **Guardrails**: WhatIf only, no live runs, inside the lab fence, files you may edit.
   - **Expected output**: how we will both know it is right (a checkpoint).
2. If anything in that shape is a guess, ask me ONE question, or state the guess and go.
3. Read before you write: explain the existing code in a few lines before changing it.
4. Small steps, show the diff, run the tests, then move on.
5. When I say something is wrong, refine from where we are. Do not start over.

## Weak vs strong (keep these as examples)

- Weak: "fix my script".
- Strong: "Goal: BaseImageBuilder.ps1 runs on PS 7 without errors. Context: builds
  Hyper-V base images on a lab host; must not touch existing VHDX files. Answer as a
  numbered list of problems with line numbers, then a diff for the top 3. Guardrails:
  read-only until I say go. Checkpoint: the AST parse is clean and Pester passes."
