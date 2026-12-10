"""JSON-lines run log: the same schema as the enterprise-logging skill (one line per step)."""
import getpass, json, os, platform, re, time, uuid
from datetime import datetime, timezone

_SECRET = re.compile(r"token|secret|password|key", re.I)


class RunLog:
    def __init__(self, kit: str, log_dir: str | None = None):
        self.run_id = str(uuid.uuid4())
        self.kit = kit
        self.dir = log_dir or os.path.join(os.getcwd(), "logs")
        stamp = datetime.now(timezone.utc).strftime("%Y%m%d")
        self.path = os.path.join(self.dir, f"{kit}-{stamp}.jsonl")
        self.results = {"ok": 0, "failed": 0, "skipped": 0}

    def write(self, action: str, target: str = "", result: str = "ok", level: str = "Info",
              dry_run: bool = False, started: float | None = None, **extra) -> dict:
        entry = {
            "time": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "runId": self.run_id, "kit": self.kit,
            "operator": _operator(), "computer": platform.node(),
            "level": level, "action": action, "target": target, "result": result,
            "whatIf": dry_run,
            "durationMs": int((time.monotonic() - started) * 1000) if started else None,
        }
        entry.update({k: v for k, v in extra.items() if not _SECRET.search(k)})
        os.makedirs(self.dir, exist_ok=True)
        with open(self.path, "a", encoding="utf-8") as fh:   # append, never rewrite
            fh.write(json.dumps(entry, default=str) + "\n")
        bucket = "failed" if result == "failed" else "skipped" if result == "skipped" else "ok"
        self.results[bucket] += 1
        return entry

    def summary(self) -> dict:
        return {"runId": self.run_id, "log": self.path, **self.results}


def _operator() -> str:
    try:
        return getpass.getuser()
    except Exception:
        return os.environ.get("USERNAME") or os.environ.get("USER") or "unknown"
