"""One wrapper for the Azure CLI. The Python twin of Invoke-AzCli.

PowerShell lesson carried over: a native command failing does NOT throw by itself.
Here subprocess.run(check=False) + an explicit returncode check does the same job,
and the argument LIST means no shell quoting problems and no injection.
"""
import json, os, shutil, subprocess
from typing import Callable, Sequence


class AzCliError(RuntimeError):
    pass


Runner = Callable[[Sequence[str]], subprocess.CompletedProcess]


def _default_runner(args: Sequence[str]) -> subprocess.CompletedProcess:
    exe = shutil.which("az") or shutil.which("az.cmd")
    if not exe:
        raise AzCliError("Azure CLI 'az' not found. Install it and run 'az login' first.")
    env = dict(os.environ, PYTHONWARNINGS="ignore")
    return subprocess.run([exe, *args], capture_output=True, text=True, env=env, check=False)


class AzCli:
    def __init__(self, runner: Runner | None = None):
        self.runner = runner or _default_runner
        self.calls: list[list[str]] = []

    def __call__(self, *args: str, parse: bool = True):
        full = [*args, "--only-show-errors", "-o", "json"]
        self.calls.append(full)
        proc = self.runner(full)
        if proc.returncode != 0:
            raise AzCliError(f"az {' '.join(args[:3])} failed (exit {proc.returncode}): {proc.stderr.strip()}")
        out = (proc.stdout or "").strip()
        if not parse or not out:
            return out
        return json.loads(out)
