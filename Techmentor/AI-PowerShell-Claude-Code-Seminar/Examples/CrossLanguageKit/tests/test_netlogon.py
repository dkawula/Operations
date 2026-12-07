import json
import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "python"))
import netlogon  # noqa: E402


class GoldenFile(unittest.TestCase):
    def test_matches_expected_json(self):
        with open(ROOT / "fixtures" / "netlogon.log", encoding="utf-8") as fh:
            got = netlogon.parse(fh)
        want = json.loads((ROOT / "fixtures" / "expected.json").read_text(encoding="utf-8"))
        self.assertEqual(got, want)

    def test_ips_sort_numerically(self):
        got = netlogon.parse([
            "12/07 08:00:00 [1] D: NO_CLIENT_SITE: B 10.0.0.10",
            "12/07 08:00:00 [1] D: NO_CLIENT_SITE: A 10.0.0.9",
        ])
        self.assertEqual([c["ip"] for c in got["missing"]], ["10.0.0.9", "10.0.0.10"])

    def test_windows_line_endings(self):
        got = netlogon.parse(["12/07 08:00:00 [1] D: NO_CLIENT_SITE: A 10.0.0.9\r\n"])
        self.assertEqual(got["missing"][0]["ip"], "10.0.0.9")


if __name__ == "__main__":
    unittest.main()
