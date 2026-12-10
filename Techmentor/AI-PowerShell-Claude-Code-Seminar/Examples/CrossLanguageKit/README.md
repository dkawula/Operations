# CrossLanguageKit: one contract, two languages (reference solution for take-home Lab T2)

Source: the NETLOGON parsing inside `Active Directory/Missing_AD_Subnets_Report.ps1` (dkawula/Operations @ `682693f`).
That script picked a log format, then overwrote its own choice on the next line. Claude found it while porting.

| Path | What |
|---|---|
| `fixtures/netlogon.log` | Sample log: repeats, other errors, a blank line, a junk line |
| `fixtures/expected.json` | The contract: what any implementation must return |
| `powershell/NetlogonParser.psm1` | `ConvertFrom-NetlogonLog` |
| `python/netlogon.py` | `parse()` plus a CLI |
| `tests/` | Pester and unittest, both against the same golden file |
| `.github/workflows/both-languages.yml` | CI on Windows and Ubuntu |

```powershell
Invoke-Pester .\tests\NetlogonParser.Tests.ps1
python -m unittest discover -s tests -p "test_*.py" -v
python .\python\netlogon.py .\fixtures\netlogon.log
```
