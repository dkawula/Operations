"""Flip of Invoke-KqlHunt.ps1 (the read-only blue-team hunt runner).

Reads a folder of .kql files, works out where each runs (Defender XDR advanced hunting
or a Sentinel / Log Analytics workspace) from its header, runs it READ-ONLY, and in
--test mode grades each result against its '// expect:' line as a detection regression
check. Results can be exported as JSON + CSV evidence with SHA-256 hashes.

Header directives (comment lines at the top of a .kql file):
  // name: Friendly name
  // source: XDR | Sentinel | LA
  // expect: rows | empty | >=N | ==N | >N | <N

Usage:
  python -m labops.kqlhunt queries --list
  python -m labops.kqlhunt queries --test --export hunt-results
"""
import argparse, csv, fnmatch, hashlib, json, os, re, sys, time
from dataclasses import dataclass, field

from .log import RunLog


@dataclass
class Hunt:
    path: str
    name: str
    source: str
    expect: str
    query: str = field(repr=False)


def parse(path: str) -> Hunt:
    text = open(path, encoding="utf-8").read()
    head = [ln.strip() for ln in text.splitlines()[:25] if ln.strip().startswith("//")]
    def directive(key):
        for ln in head:
            m = re.match(rf"//\s*{key}\s*:\s*(.+)$", ln, re.I)
            if m:
                return m.group(1).strip()
        return None
    name = directive("name")
    if not name:
        m = next((re.match(r"//\s*\d+\s*[:.-]\s*(.+)$", ln) for ln in head if re.match(r"//\s*\d+", ln)), None)
        name = m.group(1).strip() if m else os.path.splitext(os.path.basename(path))[0]
    source = (directive("source") or "").upper()
    if source not in ("XDR", "SENTINEL", "LA"):
        blob = " ".join(head).upper()
        source = "XDR" if "DEFENDER XDR ADVANCED HUNTING" in blob else \
                 "SENTINEL" if ("SENTINEL" in blob or "SECURITYEVENT" in blob) else "XDR"
    if source == "LA":
        source = "SENTINEL"
    return Hunt(path, name, source, (directive("expect") or "rows").lower(), text)


def discover(folder: str, only: str | None = None) -> list[Hunt]:
    files = sorted(f for f in os.listdir(folder) if f.lower().endswith(".kql"))
    if only:
        files = [f for f in files if fnmatch.fnmatch(f, only)]
    return [parse(os.path.join(folder, f)) for f in files]


def grade(expect: str, count: int) -> str:
    """PASS / FAIL / EMPTY. Matches Test-Expect in Invoke-KqlHunt.ps1 rule for rule,
    including the forms the first port missed: 'row', 'none', '=N', and the default."""
    e = expect.strip().lower()
    if re.fullmatch(r"rows?", e):
        return "PASS" if count > 0 else "EMPTY"
    if e in ("empty", "none"):
        return "PASS" if count == 0 else "FAIL"
    m = re.fullmatch(r"(>=|>|<|==?)\s*(\d+)", e)
    if not m:                                  # unknown expectation: treat like 'rows'
        return "PASS" if count > 0 else "EMPTY"
    op, n = m.group(1), int(m.group(2))
    ok = {">=": count >= n, ">": count > n, "<": count < n, "==": count == n, "=": count == n}[op]
    return "PASS" if ok else "FAIL"


class GraphHunting:                                  # pragma: no cover (real tenant only)
    """XDR backend: POST /security/runHuntingQuery with a token from azure-identity."""
    def __init__(self, credential=None):
        from azure.identity import DefaultAzureCredential
        self.cred = credential or DefaultAzureCredential()

    def run(self, query: str) -> list[dict]:
        import urllib.request
        token = self.cred.get_token("https://graph.microsoft.com/.default").token
        req = urllib.request.Request(
            "https://graph.microsoft.com/v1.0/security/runHuntingQuery",
            data=json.dumps({"Query": query}).encode(), method="POST",
            headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=120) as resp:
            return json.load(resp).get("results", [])


class LogAnalytics:                                  # pragma: no cover (real workspace only)
    """Sentinel backend: azure-monitor-query, no az.exe, typed tables back."""
    def __init__(self, workspace_id: str, credential=None):
        from azure.identity import DefaultAzureCredential
        from azure.monitor.query import LogsQueryClient
        self.client = LogsQueryClient(credential or DefaultAzureCredential())
        self.workspace_id = workspace_id

    def run(self, query: str) -> list[dict]:
        from datetime import timedelta
        res = self.client.query_workspace(self.workspace_id, query, timespan=timedelta(days=7))
        rows = []
        tables = getattr(res, "tables", None) or getattr(res, "partial_data", None) or []
        for table in tables:   # a partial result still returns the rows it got
            cols = [c if isinstance(c, str) else c.name for c in table.columns]
            rows += [dict(zip(cols, r)) for r in table.rows]
        return rows


def export(folder: str, hunt: Hunt, rows: list[dict]) -> list[str]:
    os.makedirs(folder, exist_ok=True)
    base = os.path.join(folder, os.path.splitext(os.path.basename(hunt.path))[0])
    with open(base + ".json", "w", encoding="utf-8") as fh:
        json.dump(rows, fh, indent=2, default=str)
    cols = sorted({k for r in rows for k in r})
    with open(base + ".csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=cols)
        w.writeheader()
        w.writerows(rows)
    return [base + ".json", base + ".csv"]


def sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def run_hunts(hunts: list[Hunt], backends: dict, export_dir: str | None = None,
              log: RunLog | None = None, throttle: float = 0.0) -> list[dict]:
    log = log or RunLog("labops-kqlhunt")
    out = []
    for h in hunts:
        t = time.monotonic()
        backend = backends.get(h.source)
        if backend is None:
            log.write("hunt", h.name, "skipped", level="Warning", source=h.source)
            out.append({"name": h.name, "source": h.source, "rows": None, "grade": "SKIPPED"})
            continue
        try:
            rows = backend.run(h.query)
        except Exception as err:
            log.write("hunt", h.name, "failed", level="Error", started=t, error=str(err))
            out.append({"name": h.name, "source": h.source, "rows": None, "grade": "ERROR", "error": str(err)})
            continue
        rec = {"name": h.name, "source": h.source, "rows": len(rows), "expect": h.expect,
               "grade": grade(h.expect, len(rows))}
        if export_dir:
            rec["files"] = {os.path.basename(p): sha256(p) for p in export(export_dir, h, rows)}
        log.write("hunt", h.name, "ok", started=t, rows=len(rows), grade=rec["grade"])
        out.append(rec)
        if throttle:
            time.sleep(throttle)
    if export_dir:
        with open(os.path.join(export_dir, "summary.json"), "w", encoding="utf-8") as fh:
            json.dump({"results": out, **log.summary()}, fh, indent=2)
    return out


def main(argv=None, backends=None) -> int:
    p = argparse.ArgumentParser(prog="labops.kqlhunt", description="Read-only KQL hunt runner")
    p.add_argument("path", nargs="?", default="queries")
    p.add_argument("--only")
    p.add_argument("--list", action="store_true", help="show what would run, run nothing")
    p.add_argument("--test", action="store_true", help="exit 1 if any query FAILs its expectation")
    p.add_argument("--export")
    p.add_argument("--workspace-id", default=os.environ.get("LAB_WORKSPACE_ID", ""))
    a = p.parse_args(argv)
    hunts = discover(a.path, a.only)
    if a.list:
        print(json.dumps([{"name": h.name, "source": h.source, "expect": h.expect,
                           "file": os.path.basename(h.path)} for h in hunts], indent=2))
        return 0
    if backends is None:                              # pragma: no cover (real run)
        backends = {"XDR": GraphHunting()}
        if a.workspace_id:
            backends["SENTINEL"] = LogAnalytics(a.workspace_id)
    results = run_hunts(hunts, backends, a.export)
    print(json.dumps(results, indent=2))
    return 1 if a.test and any(r["grade"] == "FAIL" for r in results) else 0


if __name__ == "__main__":
    sys.exit(main())
