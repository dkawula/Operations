# Porting log: PowerShell → Python

The FIXLOG for the flip. Newest first. This is what Claude Code found while porting,
and it's the best part of the exercise: **a port is a second code review.**

## 2026-12-09 - Test-Expect accepts more forms than its help says
Symptom:    first Python port graded `// expect: none`, `=2` and `row` as FAIL.
Root cause: the help text lists `rows | empty | >=N | ==N | >N | <N`, but `Test-Expect`
            also accepts `row`, `none` and a single `=`, and treats unknown values like `rows`.
Fix:        `grade()` now mirrors the regex table rule for rule.
Check:      `TestParityWithPowerShell` runs the ORIGINAL function in pwsh against 17 cases
            and compares with Python. A future change on either side fails the test.

## 2026-12-09 - Manage-AzureLab destroy had no fence
Symptom:    the original deletes any group whose name you type.
Root cause: written before the course's lab fence rules.
Fix:        `destroy()` checks tags, locks and peering before AND after the typed name.
Check:      `test_delete_refuses_untagged_locked_or_peered`.

## 2026-12-09 - Status, Start and Stop printed tables, not data
Symptom:    `az ... -o table` output can't be read by a front end or a scheduler.
Fix:        every action returns JSON on stdout plus a run summary; logs are JSON lines.
Check:      `test_dry_run_is_the_default_and_writes_nothing` parses the output.

## 2026-12-09 - One failed VM stopped the loop
Symptom:    with `$ErrorActionPreference='Stop'` a failing `az` could end the loop, or
            (because natives don't throw) silently be skipped.
Fix:        each VM's result is recorded; failures are listed and set exit code 1.
Check:      `test_one_failed_vm_does_not_hide_the_rest`.

## Side-by-side map

| PowerShell (Operations repo, `Techmentor/CRL Orlando 2026`) | Python (`labops/`) |
|---|---|
| `Manage-AzureLab.ps1 -Action Status/Start/Stop/Destroy` | `python -m labops.manage status/start/stop/destroy` |
| `az ...; if ($LASTEXITCODE) {...}` | `AzCli()` wrapper raises `AzCliError` |
| `Read-Host "Type the resource group name"` | `confirm()` callback, or `--confirm-name` headless |
| `-WhatIfPlan` (deploy) / none (manage) | dry run is the default; `--apply` to change |
| `foreach ($n in $all) { az vm deallocate ... }` | `manage_sdk.power_parallel()` |
| `Invoke-KqlHunt.ps1 -Path queries -Test -Export out` | `python -m labops.kqlhunt queries --test --export out` |
| `Read-QueryMeta` header parsing | `kqlhunt.parse()` |
| `Test-Expect` | `kqlhunt.grade()` (parity-tested) |
| `Invoke-XdrQuery` (Invoke-MgGraphRequest, else `az rest`) | `GraphHunting` (azure-identity token + urllib) |
| `Invoke-SentinelQuery` (`az monitor log-analytics query`) | `LogAnalytics` (azure-monitor-query) |
