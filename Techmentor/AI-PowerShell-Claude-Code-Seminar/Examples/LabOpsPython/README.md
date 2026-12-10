# LabOpsPython: Capstone B kit

Flip the red/blue lab's automation scripts from PowerShell to Python, side by side,
and see where Python fills the gaps PowerShell leaves in cloud automation.

The originals are in the practice repo you cloned in Lab S:
`Operations/Techmentor/CRL Orlando 2026/` (pinned at 682693f):
`Manage-AzureLab.ps1` (lab lifecycle) and `Invoke-KqlHunt.ps1` (read-only blue-team hunt runner).

| File | What it is |
|---|---|
| `labops/azcli.py` | One az wrapper: argument list, exit code checked, JSON back (the `Invoke-AzCli` twin) |
| `labops/fence.py` | The lab fence: lab-only names, deny list, tags, locks, peering |
| `labops/log.py` | JSON-lines run log, same schema as the enterprise-logging skill, secrets dropped |
| `labops/manage.py` | **The flip** of `Manage-AzureLab.ps1`: same behaviour, dry run by default, JSON out |
| `labops/manage_sdk.py` | **Where Python wins**: the Azure SDK, any sign-in, every VM in parallel |
| `labops/kqlhunt.py` | **The flip** of `Invoke-KqlHunt.ps1`, with SDK back ends and hashed evidence export |
| `tests/test_labops.py` | 15 tests, no Azure: fakes for az and the SDK, plus a parity test that runs the ORIGINAL PowerShell `Test-Expect` and compares |
| `WHY-PYTHON.md` | The gap table: what Python adds for cloud automation, and where PowerShell still wins |
| `PORTING-LOG.md` | What the port found in the original (a port is a second code review) and a PS → Py map |

## Run it (nothing touches Azure)

```powershell
cd $HOME/Seminar/Kit/Examples/LabOpsPython
python -m unittest discover -s tests -v                  # 15 tests (Mac: python3)
python -m labops.manage stop --resource-group rg-prod-core   # REFUSED by the fence
python -m labops.kqlhunt tests/fixtures/queries --list   # what would run, runs nothing
```

To run against a real lab (your own subscription, inside the fence, after the course):

```powershell
pip install -r requirements.txt
python -m labops.manage status --resource-group rg-defxdr-lab
python -m labops.manage stop   --resource-group rg-defxdr-lab            # dry run first
python -m labops.manage stop   --resource-group rg-defxdr-lab --apply
```

## The rules it keeps

- Dry run is the default (the `-WhatIf` twin). `--apply` makes changes.
- The fence runs before every change. Destroy lists what goes and needs the name typed,
  and checks the fence again just before it acts.
- Hunts are read-only. Exports get SHA-256 hashes and a summary.
- No tokens or secrets in logs or output.
