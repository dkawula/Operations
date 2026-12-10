# LegalHoldKit: Capstone A

**The request, as it arrives:** *"Put this mailbox on legal hold, make sure nothing suspicious is
going on, and be ready if this becomes a legal matter."*

LegalHoldKit does that the safe way: a read-only plan, a second person approves it, the hold goes
on, a read-only investigation looks for the usual signs of a compromised or misused mailbox, and
everything found goes into a hashed evidence pack with a chain-of-custody log. **Nothing in the
mailbox is ever changed, moved or deleted.**

It signs in through the **'Seminar - Legal Hold Case'** app you created in Lab 4 (AppRegKit
`config/seminar-apps.psd1`), and uses the same plan → approve → apply pattern as RunbookKit (Lab 8).

## The flow

| Step | Command | Changes the tenant? |
|---|---|---|
| 1. Connect | `Connect-LegalHoldCase -ConfigPath $cfg` | No. Checks the token has exactly the case's scopes and logs who signed in |
| 2. Plan | `New-LegalHoldPlan -Mailbox <smtp> -CaseName CASE-... -Reason '...' -ConfigPath $cfg` | No. Reads the mailbox, writes a hashed plan file |
| 3. Approve | `Approve-LegalHoldPlan -PlanPath <plan> -ConfigPath $cfg` (a **different person**) | No. Signs the plan by its hash. Refused for the planner and for any AI agent |
| 4. Hold | `Invoke-LegalHold -PlanPath <plan> -ConfigPath $cfg -WhatIf`, then without `-WhatIf` | **Yes**: litigation hold and/or a Purview eDiscovery case with a legal hold |
| 5. Investigate | `Get-MailboxRiskSignal -Mailbox <smtp> -ConfigPath $cfg` | No. Read-only |
| 6. Evidence | `... \| Export-EvidencePack -CaseName CASE-... -ConfigPath $cfg` | No. Local files: JSON + CSV, SHA-256 manifest, chain of custody |

**Order matters:** the hold goes on before anyone starts looking, so nothing can be deleted while
the investigation runs.

## What the investigation checks

| Category | Looks for | Source |
|---|---|---|
| InboxRules | Rules that forward or redirect outside the company, delete mail, or mark it read and hide it; rules with near-empty names | Graph `messageRules` (MailboxSettings.Read) |
| Forwarding | Mailbox-level forwarding, internal or external | Exchange Online `Get-Mailbox` |
| Delegates | Full Access and Send As granted to other people | `Get-MailboxPermission`, `Get-RecipientPermission` |
| SignIns | Legacy protocols (IMAP, POP, SMTP) that skip MFA, single-factor successes, several countries, many failures | Graph `auditLogs/signIns` (AuditLog.Read.All) |
| AuditLog | Rule changes, permission changes, mass deletion, mail access, grouped by operation and IP | Graph audit log query (AuditLogsQuery-Exchange.Read.All) |

## Permissions, and why each one

| Scope | Why |
|---|---|
| `eDiscovery.ReadWrite.All` | Create the Purview case and its legal hold (only if you use the eDiscovery method) |
| `AuditLogsQuery-Exchange.Read.All` | Query Exchange audit records. The least-privileged audit scope |
| `MailboxSettings.Read` | Read inbox rules. Read only |
| `AuditLog.Read.All` | Read sign-in logs |
| `User.Read` | Sign in |

The config loader **refuses** scopes that can change or send mail (`Mail.ReadWrite`, `Mail.Send`,
`MailboxSettings.ReadWrite` and others). You also need the Purview **eDiscovery Manager** role for the
eDiscovery method, and an Exchange role that can set holds for litigation hold. Litigation hold needs
Exchange Online Plan 2 (or E3/E5) on the mailbox.

## Guardrails (and the tests that prove them)

- Plan is read-only; `-WhatIf` returns it without writing a file.
- Two-person rule: the approver can't be the planner. **An AI agent can never approve**: the kit
  refuses when it runs inside Claude Code, and `.claude/settings.json` denies the command too.
- Any edit to the plan after approval breaks its hash, and the hold step refuses it.
- The investigation makes no write calls (a test fails if it ever calls `Set-Mailbox` or a Graph POST
  other than starting the audit query).
- Deny rules block removing rules, permissions or mail, turning a hold off, and editing the case folder.
- Every step is logged as a JSON line, including `-WhatIf` runs. No tokens are logged.

## Run the tests (no tenant needed)

```powershell
Invoke-Pester ./tests -Output Detailed     # 11 tests
```

Crash test: comment out the "not been approved" check in `Invoke-LegalHold.ps1`, run the tests, and
watch one go red.

## Live demo (instructor, TEST tenant only)

Fill in `TenantId` and `ClientId` in `config/LegalHold.Config.psd1`, then run the six steps above with
two different accounts for plan and approve. Use a test mailbox you own.
