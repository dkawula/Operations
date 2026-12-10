"""Flip of Manage-AzureLab.ps1: Status / Start / Stop / Destroy for the lab resource group.

Same behaviour as the PowerShell original, plus the course rules:
  * dry run by default (the -WhatIf twin); pass --apply to make changes,
  * the fence runs before anything changes,
  * Destroy lists what goes, then needs the group name typed,
  * every step is logged as a JSON line, and the result is JSON on stdout.

Usage:
  python -m labops.manage status  --resource-group rg-defxdr-lab
  python -m labops.manage stop    --resource-group rg-defxdr-lab            # dry run
  python -m labops.manage stop    --resource-group rg-defxdr-lab --apply
  python -m labops.manage destroy --resource-group rg-defxdr-lab --apply --confirm-name rg-defxdr-lab
"""
import argparse, json, sys, time
from typing import Callable

from .azcli import AzCli, AzCliError
from .fence import FenceError, assert_fence
from .log import RunLog

FIRST = "DC01"   # domain controller starts first so AD/DNS is up before the members


def status(az: AzCli, rg: str) -> list[dict]:
    vms = az("vm", "list", "-g", rg, "-d", "--query",
             "[].{name:name, power:powerState, privateIps:privateIps}")
    return sorted(vms or [], key=lambda v: v["name"])


def _ordered(names: list[str], dc_first: bool) -> list[str]:
    names = sorted(names)
    if dc_first and FIRST in names:
        names.remove(FIRST)
        names.insert(0, FIRST)
    return names


def power(az: AzCli, log: RunLog, rg: str, verb: str, apply: bool) -> list[dict]:
    """verb = 'start' or 'deallocate'. Returns one result per VM."""
    assert_fence(az, rg, action="Power")
    names = az("vm", "list", "-g", rg, "--query", "[].name") or []
    results = []
    for name in _ordered(names, dc_first=(verb == "start")):
        t = time.monotonic()
        if not apply:
            log.write(verb, f"{rg}/{name}", "whatif", dry_run=True)
            results.append({"vm": name, "action": verb, "result": f"What if: would {verb} {name}"})
            continue
        try:
            az("vm", verb, "-g", rg, "-n", name, parse=False)
            log.write(verb, f"{rg}/{name}", "ok", started=t)
            results.append({"vm": name, "action": verb, "result": "ok"})
        except AzCliError as err:        # one VM failing does not hide the others
            log.write(verb, f"{rg}/{name}", "failed", level="Error", started=t, error=str(err))
            results.append({"vm": name, "action": verb, "result": "failed", "error": str(err)})
    return results


def destroy(az: AzCli, log: RunLog, rg: str, apply: bool,
            confirm: Callable[[str], str], wait_seconds: int = 0) -> dict:
    assert_fence(az, rg, action="Delete")
    inside = az("resource", "list", "-g", rg, "--query", "[].{name:name, type:type}") or []
    plan = {"resourceGroup": rg, "willDelete": len(inside), "resources": inside}
    if not apply:
        log.write("destroy", rg, "whatif", dry_run=True, count=len(inside))
        return {**plan, "result": f"What if: would delete {rg} and {len(inside)} resource(s)"}
    typed = confirm(f"Type the resource group name '{rg}' to delete it (anything else cancels): ")
    if typed != rg:
        log.write("destroy", rg, "skipped", level="Warning", reason="name did not match")
        return {**plan, "result": "cancelled: name did not match, nothing deleted"}
    assert_fence(az, rg, action="Delete")          # check again just before acting
    az("group", "delete", "-n", rg, "--yes", "--no-wait", parse=False)
    log.write("destroy", rg, "submitted", count=len(inside), confirmedBy="typed-name")
    gone = False
    deadline = time.monotonic() + wait_seconds
    while wait_seconds and time.monotonic() < deadline:
        time.sleep(15)
        try:
            gone = str(az("group", "exists", "-n", rg)).lower() == "false"
        except AzCliError:
            gone = False      # an expired sign-in must never be reported as "gone"
        if gone:
            break
    return {**plan, "result": "deleted" if gone else "delete submitted"}


def main(argv: list[str] | None = None, az: AzCli | None = None,
         confirm: Callable[[str], str] = input) -> int:
    p = argparse.ArgumentParser(prog="labops.manage", description=__doc__.splitlines()[0])
    p.add_argument("action", choices=["status", "start", "stop", "destroy"])
    p.add_argument("--resource-group", default="rg-defxdr-lab")
    p.add_argument("--apply", action="store_true", help="make the change (default is a dry run)")
    p.add_argument("--confirm-name", help="headless typed confirmation for destroy")
    p.add_argument("--wait", type=int, default=0, help="seconds to wait for destroy to finish")
    p.add_argument("--log-dir")
    a = p.parse_args(argv)
    az = az or AzCli()
    log = RunLog("labops-manage", a.log_dir)
    if a.confirm_name is not None:
        confirm = lambda _prompt: a.confirm_name      # noqa: E731 (headless mode never prompts)
    try:
        if a.action == "status":
            assert_fence(az, a.resource_group, action="Read")
            out = status(az, a.resource_group)
        elif a.action in ("start", "stop"):
            verb = "start" if a.action == "start" else "deallocate"
            out = power(az, log, a.resource_group, verb, a.apply)
        else:
            out = destroy(az, log, a.resource_group, a.apply, confirm, a.wait)
    except (FenceError, AzCliError) as err:
        log.write(a.action, a.resource_group, "failed", level="Error", error=str(err))
        print(json.dumps({"error": str(err), "summary": log.summary()}))
        return 2
    print(json.dumps({"result": out, "summary": log.summary()}, indent=2, default=str))
    return 1 if log.results["failed"] else 0


if __name__ == "__main__":
    sys.exit(main())
