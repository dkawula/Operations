# AI-Powered PowerShell and Infrastructure Automation with Claude Code

Seminar kit for the TechMentor virtual hands-on seminar, December 10–11, 2026. Two days, zero to hero, every lab in your own Azure lab VM against a real Active Directory: your first Claude Code skill, modernized and tested scripts, guardrails and approval-gated runbooks, the code that built your lab, a desktop front end, and a capstone flipping a lab's automation to Python. Bring your own script (BYOS) and work on it in every lab.

## In class: your own lab VM

Nothing to install before class. Every attendee gets their own isolated Azure lab: a Windows 11 jumpbox joined to a real
Active Directory domain (`claude.lab`) with its own Windows Server 2025 domain controller. Claude Code, PowerShell 7, Git,
VS Code, Node.js, Python, Pester, PSScriptAnalyzer and the AD tools are already installed, and the repos below are already in
`$HOME\Seminar`. In the first 15 minutes you post your public IP in the chat (open https://api.ipify.org), connect with
Remote Desktop as `claude\labadmin` (password from the instructor), and sign in to Claude Code with your own Claude plan.
Lab S in the [Lab Guide](Labs/Lab-Guide.md) walks you through it. The code that built the labs is
[`Examples/ClassroomLabKit`](Examples/ClassroomLabKit) (Lab 10).

## Get the kit on your own machine (after class)

```powershell
New-Item -ItemType Directory -Path $HOME/Seminar -Force | Out-Null
Set-Location $HOME/Seminar
git clone https://github.com/dkawula/AI-PowerShell-Claude-Code-Seminar.git Kit
```

Appendix C of the [Lab Guide](Labs/Lab-Guide.md) installs the tools and clones the two practice repos at pinned commits:

- [dkawula/Hyper-V](https://github.com/dkawula/Hyper-V) at `3a87860`
- [dkawula/Operations](https://github.com/dkawula/Operations) at `682693f`

You need a paid Claude plan that includes Claude Code (Pro or higher, or a Console account).

## Where each lab's starter script is

Every lab starts from a real script (the "before") in one of the two practice repos, pinned to a commit so everyone sees the same file. The finished, tested answer (the "after") is in this kit. Links open the file at the pinned commit. In your lab VM they are already on disk under `$HOME/Seminar/Hyper-V` and `$HOME/Seminar/Operations`.

| Lab | What you do | Starter script ("before") | Finished answer ("after") in this kit |
|---|---|---|---|
| S | Your lab VM: connect, sign in, check (repos already cloned) | [Hyper-V @ 3a87860](https://github.com/dkawula/Hyper-V/tree/3a87860) · [Operations @ 682693f](https://github.com/dkawula/Operations/tree/682693f) | n/a |
| 1 | Your first skill: a script analyzer, step by step | [`Operations/Active Directory/Weekly-Health-Report.ps1`](https://github.com/dkawula/Operations/blob/682693f/Active%20Directory/Weekly-Health-Report.ps1) | [`Examples/ScriptReviewKit`](Examples/ScriptReviewKit) |
| 2 | Explain an inherited script | [`Hyper-V/BigDemo_V7.ps1`](https://github.com/dkawula/Hyper-V/blob/3a87860/BigDemo_V7.ps1) | n/a |
| 3 | Good/bad/ugly review, CLAUDE.md, skills pack | [`Hyper-V/BigDemo_V7.ps1`](https://github.com/dkawula/Hyper-V/blob/3a87860/BigDemo_V7.ps1) + [`Labs/Starter-CLAUDE.md`](Labs/Starter-CLAUDE.md) | [`Examples/ClaudeSkillsPack`](Examples/ClaudeSkillsPack) |
| 4 | Instructor demo: apps as code, sign-in, MCP (needs a tenant; try it later) | Every sign-in in [`Operations`](https://github.com/dkawula/Operations/tree/682693f/) (search the repo) + [`Examples/AppRegKit/config/seminar-apps.psd1`](Examples/AppRegKit/config/seminar-apps.psd1) | [`Examples/AppRegKit`](Examples/AppRegKit), [`Examples/ConnectKit`](Examples/ConnectKit) |
| 5 | Audit and inventory a library | The whole [`Operations`](https://github.com/dkawula/Operations/tree/682693f/) repo (about 140 scripts) | n/a (your INVENTORY.md) |
| 6 | Modernize a first script | [`Operations/Active Directory/Weekly-Health-Report.ps1`](https://github.com/dkawula/Operations/blob/682693f/Active%20Directory/Weekly-Health-Report.ps1) | [`Examples/HealthReportKit`](Examples/HealthReportKit) |
| 7 | Agentic testing | Your Lab 6 module (or [`Examples/HealthReportKit`](Examples/HealthReportKit)) | [`Examples/HealthReportKit/tests`](Examples/HealthReportKit/tests) |
| 8 | Guardrails and approval-gated runbooks | Your `.claude/settings.json`; the runbook is built new | [`Examples/RunbookKit`](Examples/RunbookKit) |
| 9 | Instructor demo: Graph and Intune (needs a tenant; try it later) | [`Operations/Office365/IntuneDeviceManagement.ps1`](https://github.com/dkawula/Operations/blob/682693f/Office365/IntuneDeviceManagement.ps1) | [`Examples/IntuneDeviceKit`](Examples/IntuneDeviceKit) |
| 10 | The code that built your lab | [`Examples/ClassroomLabKit`](Examples/ClassroomLabKit) | [`Examples/ClassroomLabKit/tests`](Examples/ClassroomLabKit/tests) (take-home: [`Examples/AzLabKit`](Examples/AzLabKit)) |
| 11 | Electron front end | [`Examples/ElectronStarter/SampleKit/SampleKit.ps1`](Examples/ElectronStarter/SampleKit/SampleKit.ps1) | [`Examples/ElectronStarter`](Examples/ElectronStarter) |
| 12 | Ship it | Your module from Labs 6 to 11 | n/a |
| 13 A | Instructor demo / take-home: legal hold + investigation | Built new from the request in the guide | [`Examples/LegalHoldKit`](Examples/LegalHoldKit) |
| 13 | Capstone: lab build story + flip to Python | [`Operations/Techmentor/CRL Orlando 2026/Manage-AzureLab.ps1`](https://github.com/dkawula/Operations/blob/682693f/Techmentor/CRL%20Orlando%202026/Manage-AzureLab.ps1) · [`…/Invoke-KqlHunt.ps1`](https://github.com/dkawula/Operations/blob/682693f/Techmentor/CRL%20Orlando%202026/Invoke-KqlHunt.ps1) · [`…/Deploy-AzureLab.ps1`](https://github.com/dkawula/Operations/blob/682693f/Techmentor/CRL%20Orlando%202026/Deploy-AzureLab.ps1) (read only) | [`Examples/LabOpsPython`](Examples/LabOpsPython) |
| T1 | Take-home: extend Claude Code | [`Operations/MDE/MDE_DUO_Daily_Compliance_Report.ps1`](https://github.com/dkawula/Operations/blob/682693f/MDE/MDE_DUO_Daily_Compliance_Report.ps1) · [`…/WDS/WDS_Weekly_Status.ps1`](https://github.com/dkawula/Operations/blob/682693f/WDS/WDS_Weekly_Status.ps1) · [`…/Hyper-V/BaseImageBuilder.ps1`](https://github.com/dkawula/Operations/blob/682693f/Hyper-V/BaseImageBuilder.ps1) | n/a (your skill and subagent) |
| T2 | Take-home: cross-language | [`Operations/Active Directory/Missing_AD_Subnets_Report.ps1`](https://github.com/dkawula/Operations/blob/682693f/Active%20Directory/Missing_AD_Subnets_Report.ps1) | [`Examples/CrossLanguageKit`](Examples/CrossLanguageKit) |

## What's here

| Folder / file | What it is |
|---|---|
| [`Labs/Lab-Guide.md`](Labs/Lab-Guide.md) | Setup, 13 hands-on labs (two capstones), 2 take-home labs and BYOS show and tell, with the exact prompts, checkpoints and a BYOS option in every lab |
| [`Labs/BYOS-Guide.md`](Labs/BYOS-Guide.md) | Bring your own script: intake sheet, four tracks, the BYOS version of every lab |
| [`Labs/Prompt-Library.md`](Labs/Prompt-Library.md) | Every prompt from the labs, by lab |
| [`Labs/Things-We-Figured-Out.md`](Labs/Things-We-Figured-Out.md) | Recipes: problem, prompt, result |
| [`Labs/Prompting-Cheat-Sheet.md`](Labs/Prompting-Cheat-Sheet.md) | Prompting cheat sheet: keep it open beside Claude (also .docx and .pdf) |
| [`Labs/Starter-CLAUDE.md`](Labs/Starter-CLAUDE.md) | A starter CLAUDE.md for PowerShell repos |
| [`Examples/ClaudeSkillsPack/`](Examples/ClaudeSkillsPack/) | The instructor's 20 Claude Code skills, CLAUDE.md and deny rules, with an installer. Level up your Claude Code in 10 minutes |
| [`Examples/`](Examples/) | Tested reference answers for the build labs. If you get stuck, copy the matching kit and keep going |

| Example kit | Lab |
|---|---|
| ClaudeSkillsPack | 3: 20 skills, CLAUDE.md and deny rules |
| ScriptReviewKit | 1: the /ps-review skill: find, report, auto-fix a copy, compare, hash-chained audit log |
| AppRegKit, ConnectKit | 4 (demo): Entra apps as code, MCP servers, MFA sign-in, isolated az profiles |
| HealthReportKit | 6, 7: modernize a script into a tested module |
| RunbookKit | 8: approval-gated runbooks (plan, second-person approval, hash-checked run, undo) |
| IntuneDeviceKit | 9 (demo): Microsoft Graph and Intune |
| ClassroomLabKit | 10: builds the six classroom labs (own resource group + VNet each, DC + Windows 11 jumpbox, RDP /32 only) |
| AzLabKit | take-home: a fenced single-VM Azure lab with safety rails |
| ElectronStarter | 11: a safe desktop window over your kit's headless `-Action` mode |
| LegalHoldKit | Capstone A (demo / take-home): legal hold, two-person approval, read-only investigation, hashed evidence |
| LabOpsPython | 13 Capstone B: lab scripts flipped to Python, with a parity test and WHY-PYTHON.md |
| CrossLanguageKit | T2 (take-home): one contract, PowerShell and Python |
| DemoLabKit, Framework-Starter | Extra patterns: test rings, a module skeleton |
| WhatIf-Tour | Every lab step that changes something, simulated with `-WhatIf` against a fake Azure, Graph, Exchange, AD and Hyper-V |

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
Set-Location Examples/LabOpsPython; python -m unittest discover -s tests; Set-Location ../..
Set-Location Examples/ElectronStarter; npm install; npm test; Set-Location ../..
```

Every test mocks Azure, Graph, AD and Hyper-V, so they run on any laptop with no tenant. Expected totals are in [`Examples/TEST-RESULTS.md`](Examples/TEST-RESULTS.md).

## Safety

- Every step that changes something supports `-WhatIf`.
- Azure work is fenced: the lab gets its own new resource group (`rg-seminar-lab`) and its own private VNet, never peered. The kit refuses to build into, or delete, a resource group it didn't create, and refuses deny-listed subscriptions (`*prod*`, `*customer*`) even if you type the name.
- Deleting needs the kit's tags, no locks, no peering and the name typed back. Claude Code's settings deny it every delete: you run the teardown.
- Use a **test** tenant and a **lab** subscription. Lab 10 is simulated in class. If you build it for real afterwards, it creates billable Azure resources: run its tear-down step.

## License

MIT. See [LICENSE](LICENSE).
