---
name: public-repo-scrub
description: Use before anything is copied to a public GitHub repo or shared with students. Build a separate scrubbed copy and prove it is clean.
---

# Scrub before you publish

## What I want Claude Code to do

1. Never publish the working folder. Build a separate `<name>-GitHub` copy and
   publish only that.
2. Leave out: logs, transcripts, plans, reports, secrets, `.mcp.json`,
   `settings.local.json`, fix logs that name customers, instructor-only notes, zips.
   Add them to `.gitignore` too.
3. Replace every real name with a placeholder:
   - customers and tenants become `contoso.example` or "a customer";
   - real domains become `lab.local`;
   - subscription and tenant IDs become empty settings or `00000000-...`;
   - email addresses use `@contoso.example`.
4. Scan the copy and show me the results: email addresses, GUIDs, IP addresses outside
   lab ranges, known customer names, `eyJ` tokens, `password=`.
   Explain every hit or fix it.
5. Add a LICENSE and an attendee README (how to clone, how to run safely).
6. After I push, clone the repo fresh and rerun the tests, so we test what
   attendees will actually get.
