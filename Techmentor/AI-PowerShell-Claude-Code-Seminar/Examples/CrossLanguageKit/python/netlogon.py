"""Python half of the cross-language pair. Same contract as powershell/NetlogonParser.psm1.

Usage:  python netlogon.py path/to/netlogon.log   -> prints the JSON report
"""
from __future__ import annotations

import ipaddress
import json
import re
import sys
from typing import Iterable

MISSING = re.compile(
    r"^(?P<date>\d{2}/\d{2}) (?P<time>\d{2}:\d{2}:\d{2}) \[\d+\] (?P<domain>[^:\s]+): "
    r"NO_CLIENT_SITE: (?P<computer>\S+) (?P<ip>\d{1,3}(?:\.\d{1,3}){3})\s*$"
)
ANY_ENTRY = re.compile(r"^\d{2}/\d{2} \d{2}:\d{2}:\d{2} \[\d+\]")


def parse(lines: Iterable[str]) -> dict:
    clients: dict[tuple[str, str], dict] = {}
    other = unparsed = 0
    for raw in lines:
        line = raw.rstrip("\r\n")
        if not line.strip():
            continue
        m = MISSING.match(line)
        if m:
            key = (m["computer"], m["ip"])
            if key in clients:
                clients[key]["count"] += 1
            else:
                clients[key] = {
                    "computer": m["computer"],
                    "ip": m["ip"],
                    "domain": m["domain"],
                    "first_seen": f"{m['date']} {m['time']}",
                    "count": 1,
                }
        elif ANY_ENTRY.match(line):
            other += 1
        else:
            unparsed += 1

    missing = sorted(clients.values(), key=lambda c: (ipaddress.ip_address(c["ip"]), c["computer"]))
    groups: dict[ipaddress.IPv4Network, int] = {}
    for c in missing:
        net = ipaddress.ip_network(f"{c['ip']}/24", strict=False)
        groups[net] = groups.get(net, 0) + 1
    subnets = [{"subnet": str(n), "clients": groups[n]} for n in sorted(groups)]
    return {"missing": missing, "suggested_subnets": subnets, "other_errors": other, "unparsed": unparsed}


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python netlogon.py <netlogon.log>")
    with open(sys.argv[1], encoding="utf-8", errors="replace") as fh:
        print(json.dumps(parse(fh), indent=2))
