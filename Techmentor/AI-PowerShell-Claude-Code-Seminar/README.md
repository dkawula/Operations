# AI-Powered PowerShell and Infrastructure Automation with Claude Code

Seminar kit for the TechMentor virtual hands-on seminar, December 10–11, 2026. Two days, 14 labs: from your first Claude Code session, through agentic testing and safe sign-in to Azure and Microsoft Graph, to full infrastructure automation and cross-language work. Bring your own script (BYOS) and work on it in every lab.

## Get the kit

```powershell
New-Item -ItemType Directory -Path $HOME/Seminar -Force | Out-Null
Set-Location $HOME/Seminar
git clone https://github.com/dkawula/AI-PowerShell-Claude-Code-Seminar.git Kit
```

Then follow **Lab S (setup)** in [`Labs/Lab-Guide.md`](Labs/Lab-Guide.md). It installs the tools and clones the two practice repos at pinned commits:

- [dkawula/Hyper-V](https://github.com/dkawula/Hyper-V) at `3a87860`
- [dkawula/Operations](https://github.com/dkawula/Operations) at `682693f`

You need a paid Claude plan that includes Claude Code (Pro or higher, or a Console account). Lab S explains the options.

## What's here

| Folder / file | What it is |
|---|---|
| [`Labs/Lab-Guide.md`](Labs/Lab-Guide.md) | Setup, 14 hands-on labs and the BYOS capstone, with the exact prompts, checkpoints and a BYOS option in every lab |
| [`Labs/BYOS-Guide.md`](Labs/BYOS-Guide.md) | Bring your own script: intake sheet, four tracks, the BYOS version of every lab |
| [`Labs/Prompt-Library.md`](Labs/Prompt-Library.md) | Every prompt from the labs, by lab |
| [`Labs/Things-We-Figured-Out.md`](Labs/Things-We-Figured-Out.md) | Recipes: problem, prompt, result |
| [`Labs/Starter-CLAUDE.md`](Labs/Starter-CLAUDE.md) | A starter CLAUDE.md for PowerShell repos |
| [`Examples/`](Examples/) | Tested reference answers for the build labs. If you get stuck, copy the matching kit and keep going |

| Example kit | Lab |
|---|---|
| HealthReportKit | 5, 6: modernize a script into a tested module |
| RunbookKit | 8: approval-gated runbooks (plan, second-person approval, hash-checked run, undo) |
| ConnectKit | 9: MCP servers, MFA sign-in, isolated az profiles, least-privilege Graph |
| IntuneDeviceKit | 10: Microsoft Graph and Intune |
| AzLabKit | 11: a throwaway Azure lab with safety rails |
| CrossLanguageKit | 13: one contract, PowerShell and Python |
| DemoLabKit, AppRegKit, Framework-Starter | Extra patterns: test rings, app registrations as code, a module skeleton |
| WhatIf-Tour | Every lab step that changes something, simulated with `-WhatIf` against a fake Azure, Graph, AD and Hyper-V |

## Simulate before you touch anything real

```powershell
./Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1                  # every kit
./Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1 -Kit AzLabKit    # one kit
```

It loads every kit against stand-ins for `az`, Microsoft Graph, Active Directory and Hyper-V, runs each changing step with `-WhatIf`, and shows each guardrail refusing. Nothing real is called.

## Run the tests

PowerShell 7.4+ and Pester 5.6.1:

```powershell
Invoke-Pester ./Examples/*/tests
python -m unittest discover -s Examples/CrossLanguageKit/tests -p "test_*.py"
```

Every test mocks Azure, Graph, AD and Hyper-V, so they run on any laptop with no tenant. Expected totals are in [`Examples/TEST-RESULTS.md`](Examples/TEST-RESULTS.md).

## Safety

- Every step that changes something supports `-WhatIf`.
- Azure work is fenced: the lab gets its own new resource group (`rg-seminar-lab`) and its own private VNet, never peered. The kit refuses to build into, or delete, a resource group it didn't create, and refuses deny-listed subscriptions (`*prod*`, `*customer*`) even if you type the name.
- Deleting needs the kit's tags, no locks, no peering and the name typed back. Claude Code's settings deny it every delete: you run the teardown.
- Use a **test** tenant and a **lab** subscription. Lab 11 creates billable Azure resources for about an hour if you build it for real: run its tear-down step.

## License

MIT. See [LICENSE](LICENSE).
