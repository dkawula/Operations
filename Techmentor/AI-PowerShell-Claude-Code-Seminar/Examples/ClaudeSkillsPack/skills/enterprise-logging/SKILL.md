---
name: enterprise-logging
description: Use for every script or module that does real work. Add structured JSON-lines logging, a per-run transcript and an end-of-run summary, so any run can be audited later.
---

# Enterprise logging

## What I want Claude Code to do

1. Give the kit ONE private log function (for example `Write-KitLog`) and call it for
   every step. Never scatter `Write-Host` as the only record.
2. Each entry is one JSON line (`.jsonl`), appended, never rewritten, with:
   `time` (UTC, ISO 8601), `runId` (one GUID per run), `operator`, `computer`,
   `level` (Info/Warning/Error), `action`, `target`, `result`, `durationMs`, and
   `whatIf` (true/false).
3. Start a transcript per run: `Start-Transcript` to `logs\<kit>-<yyyyMMdd-HHmmss>.log`,
   and `Stop-Transcript` in a `finally` block so it closes even on failure.
4. Put `logs\` BESIDE the script (or a configured path), not hidden in a temp folder,
   so I can open it, share it and hand it to Claude to read.
5. Logging still happens under `-WhatIf`: pass `-WhatIf:$false` to the log writes.
   A dry run must leave an audit trail too.
6. Never log secrets. The log function drops any key that matches
   `token|secret|password|key` before writing, and never logs a full access token.
7. Log every native command (`az`, `git`, `winget`) with its arguments (secrets masked)
   and its exit code.
8. On error, log the message, the failing command and `$_.ScriptStackTrace`, then rethrow.
9. Finish every run with a summary: what succeeded, what failed, what was skipped,
   and where the log and transcript are.
10. Add a retention setting (for example keep 30 days) and clean up old logs at start.

## Done means

A Pester test proves: a -WhatIf run still writes a log line, a secret key never
reaches the file, and an error is logged before it is rethrown.
