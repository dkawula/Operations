# ConnectKit: house rules for Claude

## Sign-in
- **I sign in, you don't.** Never run `az login`, `Connect-MgGraph` or `Connect-LabTenant` yourself. Ask me to run it in my own terminal.
- Never print, log, decode or echo an access token, client secret or certificate. If a command would show one, don't run it.
- Always show the context (user, tenant, subscription, az profile) before anything that changes Azure.
- Delegated sign-in with MFA for people. Managed identity or a certificate for automation. Never a client secret in code or config.

## Graph
- Use the smallest scope from `config/ConnectKit.psd1`. If a scope is missing, tell me; don't add a wider one.
- Check scopes and cmdlets against Microsoft Learn (the `microsoft-learn` MCP server) before writing code.

## Code
- Every native `az` call goes through `Invoke-AzCli`.
- Anything that changes state: `SupportsShouldProcess`. Tests mock `Invoke-AzCli` and Graph; they never need a tenant.
- Run `Invoke-Pester ./tests` before you say "done".
