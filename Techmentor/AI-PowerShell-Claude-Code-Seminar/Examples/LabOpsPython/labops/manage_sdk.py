"""Where Python pulls ahead: the same Start/Stop, using the Azure SDK instead of the az CLI.

What changes compared with the flip in manage.py:
  * no az.exe process per VM: one signed-in client, typed objects, real exceptions,
  * sign-in through azure-identity's DefaultAzureCredential (az login, managed identity,
    workload identity in a pipeline, VS Code ...) with no code change,
  * all VMs start or stop AT THE SAME TIME (long-running operations + a thread pool),
    so 6 VMs take about as long as 1 instead of 6 x 2 minutes.

Needs: pip install -r requirements.txt   (tests inject a fake client and need nothing)
"""
from concurrent.futures import ThreadPoolExecutor, as_completed
import time

from .fence import check_names
from .log import RunLog

FIRST = "DC01"


def make_client(subscription_id: str):            # pragma: no cover (real Azure only)
    from azure.identity import DefaultAzureCredential
    from azure.mgmt.compute import ComputeManagementClient
    return ComputeManagementClient(DefaultAzureCredential(), subscription_id)


def power_parallel(client, rg: str, verb: str, apply: bool, log: RunLog | None = None,
                   max_workers: int = 8) -> list[dict]:
    """verb = 'start' or 'deallocate'. DC01 goes first and alone when starting."""
    check_names(rg)
    log = log or RunLog("labops-sdk")
    names = sorted(vm.name for vm in client.virtual_machines.list(rg))
    if not apply:
        for n in names:
            log.write(verb, f"{rg}/{n}", "whatif", dry_run=True)
        return [{"vm": n, "action": verb, "result": f"What if: would {verb} {n}"} for n in names]

    begin = getattr(client.virtual_machines, f"begin_{verb}")
    results: list[dict] = []

    def run(name: str) -> dict:
        t = time.monotonic()
        try:
            begin(rg, name).result()              # wait for this VM's long-running operation
            log.write(verb, f"{rg}/{name}", "ok", started=t)
            return {"vm": name, "action": verb, "result": "ok"}
        except Exception as err:                  # SDK raises; one failure never hides the rest
            log.write(verb, f"{rg}/{name}", "failed", level="Error", started=t, error=str(err))
            return {"vm": name, "action": verb, "result": "failed", "error": str(err)}

    if verb == "start" and FIRST in names:
        names.remove(FIRST)
        results.append(run(FIRST))
    with ThreadPoolExecutor(max_workers=max_workers) as pool:
        for fut in as_completed([pool.submit(run, n) for n in names]):
            results.append(fut.result())
    return sorted(results, key=lambda r: (r["vm"] != FIRST, r["vm"]))
