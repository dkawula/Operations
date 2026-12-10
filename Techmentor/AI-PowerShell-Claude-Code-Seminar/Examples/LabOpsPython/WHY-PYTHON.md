# Why Python fills the holes PowerShell leaves in cloud automation

PowerShell is still the best tool for **Windows, Active Directory, Exchange, Hyper-V and
anything you'd do from an admin's console**. Keep it there. But once the job is mostly
"call cloud APIs, at scale, from a pipeline or a function", Python has real advantages.
This kit shows each one on the same lab scripts, side by side.

| Gap in PowerShell cloud automation | What Python gives you | Shown in |
|---|---|---|
| `az` is a separate process per call, and a failure doesn't throw | One signed-in SDK client, typed objects, real exceptions | `manage_sdk.py` vs `Manage-AzureLab.ps1` |
| Doing 20 VMs at once means jobs or runspaces | Long-running operations + a thread pool (or `asyncio`) in a few lines | `power_parallel()`: 6 VMs take about as long as 1 |
| Sign-in differs on a laptop, a pipeline and a function | `DefaultAzureCredential`: az login, managed identity, workload identity, same code | `make_client()` |
| Azure SDKs ship to Python first and most completely | `azure-mgmt-*`, `azure-monitor-query`, Graph, every new service on day one | `LogAnalytics` back end, no `az monitor` parsing |
| Serverless and containers | Azure Functions / Container Apps / Lambda images are Python-first, small and fast to start | (take-home: wrap `kqlhunt.run_hunts` in a timer Function) |
| Data work on results | `csv`, `json`, `hashlib` in the standard library; pandas when you need it | `export()` + SHA-256 evidence |
| Testing cloud code | `unittest`/`pytest` with fakes injected; no module-scoped `Mock` tricks | `tests/test_labops.py`: 15 tests, no Azure |
| AI and automation glue | The Anthropic, OpenAI and Azure AI SDKs, LangChain, MCP servers: Python first | (take-home: an MCP server over `labops`) |

## Where PowerShell still wins (say this out loud)

- Anything on a Windows box: AD, GPO, Hyper-V, Exchange Online, Defender, the registry.
- Remoting, JEA, Just Enough Admin endpoints.
- Admins already know it, and the Graph and Az modules are good.
- Inside a VM, `az vm run-command` runs **PowerShell**. The lab's guest scripts stay PowerShell.

**The rule of thumb for this course:** PowerShell for the box, Python for the cloud fleet,
and the same JSON contract between them so either side can be swapped.
