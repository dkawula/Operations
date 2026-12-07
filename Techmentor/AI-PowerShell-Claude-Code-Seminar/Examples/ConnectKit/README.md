# ConnectKit

Sign in to an Azure / Entra tenant the way you'd want a teammate to: in its own az profile, with MFA, with the context on screen, with a typed subscription name, with proof from the token that MFA happened, and with a log line that holds no secrets. Plus scoped Graph, logged REST calls with retry, and a project `.mcp.json` that gives Claude Code the Microsoft Learn docs and a **read-only** Azure MCP Server.

Seminar Lab 9 (M10). 20 Pester tests, no tenant needed.

## The pattern

| Piece | Function | Why |
|---|---|---|
| Isolated az profile | `Use-IsolatedAzProfile` | `$env:AZURE_CONFIG_DIR` per tenant. A lab login can't leak into a customer session. The Azure MCP Server follows it too. |
| MFA sign-in | `Connect-LabTenant -DeviceCode` | Browser or device code, always against the configured tenant. |
| Look before you act | `Get-AzContextSummary`, `Assert-SafeSubscription` | Banner, wrong-tenant check, deny list, case-sensitive typed name. |
| Prove MFA | `Test-MfaToken -Require` | Reads the `amr` claim of your own token. Single-factor sign-in = stop. |
| Least-privilege Graph | `Connect-GraphScoped -Access Read` | Only the scopes in config, `-ContextScope Process`, warns about extra consented scopes. |
| APIs | `Invoke-LabApi` | Token from the isolated profile, https only, retry on 429/503, `-WhatIf` for writes, logged. |
| Evidence | `Get-SignInEvidence` | Your Entra sign-in log rows: did each one satisfy MFA? (AuditLog.Read.All, Entra ID P1/P2) |
| MCP | `New-McpConfig -IncludeAzure [-WindowsNpx]` | Learn docs over HTTP, Azure MCP read-only over stdio, no keys in the file. |

## Use it

```powershell
Import-Module ./ConnectKit/ConnectKit.psd1
# Edit config/ConnectKit.psd1: your TEST tenant id, deny list, scopes.
$ctx = Connect-LabTenant -ConfigPath ./config/ConnectKit.psd1 -DeviceCode   # you sign in, with MFA
Invoke-LabApi -Uri "https://management.azure.com/subscriptions/$($ctx.SubscriptionId)/resourcegroups?api-version=2021-04-01"
Connect-GraphScoped -ConfigPath ./config/ConnectKit.psd1 -Access Read -DeviceCode
Get-SignInEvidence -UserPrincipalName $ctx.User -Top 5
claude      # started from THIS window, so Claude's az calls and the Azure MCP Server use the isolated profile
```

`.claude/settings.json` stops Claude from signing in, printing tokens or reading the az profile folders, lets it use the Learn docs freely, and makes it ask before every Azure MCP call. `CLAUDE.md` says the same in words.

On native Windows, `npx`-based MCP servers need the `cmd /c` wrapper: `New-McpConfig -WindowsNpx` writes it.
