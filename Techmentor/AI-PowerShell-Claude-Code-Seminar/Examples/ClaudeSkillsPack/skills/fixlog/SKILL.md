---
name: fixlog
description: Use whenever you fix a bug or change behaviour in a kit or lab. Keep a running FIXLOG.md, newest first, so the story of the work is never lost.
---

# Keep a FIXLOG

## What I want Claude Code to do

For every fix, add an entry at the TOP of `FIXLOG.md`:

```
## 2026-12-09 - short title
Symptom:    what I saw (error text, wrong output)
Root cause: why it really happened
Fix:        what changed, in which file
Check:      the test or run that proves it
```

- Write the real root cause, not the first guess. (A "DNS problem" once turned out
  to be a command line that was too long.)
- Keep passwords, customer names and IDs out of it.
- I mine this file for books, slides and war stories, so write it for a reader.
