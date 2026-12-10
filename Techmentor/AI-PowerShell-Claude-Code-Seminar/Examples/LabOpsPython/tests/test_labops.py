import io, json, os, shutil, subprocess, sys, tempfile, unittest
from contextlib import redirect_stdout
from types import SimpleNamespace

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

from labops import kqlhunt, manage, manage_sdk                      # noqa: E402
from labops.azcli import AzCli                                       # noqa: E402
from labops.fence import FenceError, check_names                    # noqa: E402
from labops.log import RunLog                                        # noqa: E402

WRITES = ("start", "deallocate", "delete", "create")


class FakeAz:
    """Stands in for az.exe. Reads come from canned data; writes are recorded."""
    def __init__(self, tags=None, locks=None, peered=False, fail_vm=None, exists=True):
        self.tags = {"createdBy": "AzLabKit", "purpose": "training"} if tags is None else tags
        self.locks, self.peered, self.fail_vm, self.exists = locks or [], peered, fail_vm, exists
        self.writes = []

    def __call__(self, args):
        a = list(args)
        ok = lambda out: subprocess.CompletedProcess(a, 0, json.dumps(out), "")   # noqa: E731
        if a[:2] == ["group", "exists"]:
            return ok(self.exists)
        if a[:2] == ["group", "show"]:
            return ok({"name": a[3], "tags": self.tags})
        if a[:2] == ["lock", "list"]:
            return ok(self.locks)
        if a[:3] == ["network", "vnet", "list"]:
            return ok([{"name": "vnet-lab", "virtualNetworkPeerings": [{"name": "p"}] if self.peered else []}])
        if a[:2] == ["vm", "list"]:
            if "-d" in a:
                return ok([{"name": n, "power": "VM running", "privateIps": "10.250.1.4"} for n in ("WIN11", "DC01")])
            return ok(["WIN11", "DC01", "SRV01"])
        if a[:2] == ["resource", "list"]:
            return ok([{"name": "DC01", "type": "Microsoft.Compute/virtualMachines"}])
        if a[0] in ("vm", "group") and a[1] in WRITES:
            self.writes.append(a)
            if self.fail_vm and self.fail_vm in a:
                return subprocess.CompletedProcess(a, 1, "", "ERROR: quota")
            return subprocess.CompletedProcess(a, 0, "", "")
        raise AssertionError(f"unexpected az call {a}")


class LabOpsCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.log = RunLog("test", self.tmp)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)


class TestFence(LabOpsCase):
    def test_refuses_names_that_are_not_lab_groups(self):
        for bad in ("rg-prod-core", "production", "rg-lab;rm", ""):
            with self.assertRaises(FenceError):
                check_names(bad)

    def test_refuses_deny_listed_subscription(self):
        with self.assertRaises(FenceError):
            check_names("rg-seminar-lab", "Contoso PROD")

    def test_delete_refuses_untagged_locked_or_peered(self):
        for fake in (FakeAz(tags={}), FakeAz(locks=[{"name": "keep"}]), FakeAz(peered=True)):
            with self.assertRaises(FenceError):
                manage.destroy(AzCli(fake), self.log, "rg-seminar-lab", True, lambda _: "rg-seminar-lab")
            self.assertEqual(fake.writes, [])


class TestManageFlip(LabOpsCase):
    def test_dry_run_is_the_default_and_writes_nothing(self):
        fake = FakeAz()
        with redirect_stdout(io.StringIO()) as out:
            rc = manage.main(["stop", "--resource-group", "rg-seminar-lab", "--log-dir", self.tmp], az=AzCli(fake))
        self.assertEqual(rc, 0)
        self.assertEqual(fake.writes, [])
        self.assertIn("What if: would deallocate DC01", out.getvalue())

    def test_start_puts_dc01_first(self):
        fake = FakeAz()
        manage.power(AzCli(fake), self.log, "rg-seminar-lab", "start", apply=True)
        self.assertEqual([w[w.index("-n") + 1] for w in fake.writes], ["DC01", "SRV01", "WIN11"])

    def test_one_failed_vm_does_not_hide_the_rest(self):
        fake = FakeAz(fail_vm="SRV01")
        res = manage.power(AzCli(fake), self.log, "rg-seminar-lab", "deallocate", apply=True)
        self.assertEqual([r["result"] for r in res], ["ok", "failed", "ok"])
        self.assertEqual(self.log.results["failed"], 1)

    def test_destroy_needs_the_typed_name(self):
        fake = FakeAz()
        res = manage.destroy(AzCli(fake), self.log, "rg-seminar-lab", True, lambda _: "yes")
        self.assertIn("cancelled", res["result"])
        self.assertEqual(fake.writes, [])
        res = manage.destroy(AzCli(fake), self.log, "rg-seminar-lab", True, lambda _: "rg-seminar-lab")
        self.assertEqual(fake.writes[0][:2], ["group", "delete"])

    def test_log_is_json_lines_with_no_secrets(self):
        self.log.write("probe", "x", accessToken="eyJabc", clientSecret="s")
        line = json.loads(open(self.log.path).read().splitlines()[-1])
        self.assertEqual(line["runId"], self.log.run_id)
        self.assertNotIn("accessToken", line)
        self.assertNotIn("clientSecret", line)


class FakeCompute:
    """Fake azure-mgmt-compute client: begin_* returns a poller whose result() can fail."""
    def __init__(self, names, fail=None):
        self.order, self.fail = [], fail
        vms = SimpleNamespace()
        vms.list = lambda rg: [SimpleNamespace(name=n) for n in names]
        def begin(verb):
            def call(rg, name):
                self.order.append((verb, name))
                def result():
                    if name == self.fail:
                        raise RuntimeError("OperationNotAllowed")
                return SimpleNamespace(result=result)
            return call
        vms.begin_start, vms.begin_deallocate = begin("start"), begin("deallocate")
        self.virtual_machines = vms


class TestSdkVersion(LabOpsCase):
    def test_parallel_start_runs_dc01_alone_first(self):
        fake = FakeCompute(["WIN11", "DC01", "WIN11B", "SRV01"])
        res = manage_sdk.power_parallel(fake, "rg-seminar-lab", "start", True, self.log)
        self.assertEqual(fake.order[0], ("start", "DC01"))
        self.assertEqual({r["vm"] for r in res}, {"DC01", "WIN11", "WIN11B", "SRV01"})

    def test_dry_run_calls_nothing(self):
        fake = FakeCompute(["DC01", "WIN11"])
        res = manage_sdk.power_parallel(fake, "rg-seminar-lab", "deallocate", False, self.log)
        self.assertEqual(fake.order, [])
        self.assertTrue(all(r["result"].startswith("What if:") for r in res))

    def test_failure_is_reported_not_raised(self):
        fake = FakeCompute(["DC01", "WIN11"], fail="WIN11")
        res = manage_sdk.power_parallel(fake, "rg-seminar-lab", "deallocate", True, self.log)
        self.assertEqual({r["vm"]: r["result"] for r in res}, {"DC01": "ok", "WIN11": "failed"})


class FakeBackend:
    def __init__(self, rows):
        self.rows = rows
    def run(self, query):
        return [{"n": i} for i in range(self.rows)]


class TestKqlHunt(LabOpsCase):
    Q = os.path.join(HERE, "fixtures", "queries")

    def test_headers_are_read_like_the_original(self):
        h = {x.name: x for x in kqlhunt.discover(self.Q)}
        self.assertEqual(h["Endpoint telemetry coverage"].source, "XDR")
        self.assertEqual(h["Sign-in failures in the lab window"].source, "SENTINEL")
        self.assertEqual(h["No unsigned drivers loaded"].source, "SENTINEL")
        self.assertEqual(h["No unsigned drivers loaded"].expect, "empty")

    def test_test_mode_grades_and_exports_hashed_evidence(self):
        out_dir = os.path.join(self.tmp, "hunt")
        res = kqlhunt.run_hunts(kqlhunt.discover(self.Q), {"XDR": FakeBackend(3), "SENTINEL": FakeBackend(0)},
                                out_dir, self.log)
        self.assertEqual([r["grade"] for r in res], ["PASS", "EMPTY", "PASS"])
        for r in res:
            for fname, digest in r["files"].items():
                self.assertEqual(kqlhunt.sha256(os.path.join(out_dir, fname)), digest)
        self.assertTrue(os.path.exists(os.path.join(out_dir, "summary.json")))

    def test_list_mode_runs_nothing(self):
        with redirect_stdout(io.StringIO()) as out:
            rc = kqlhunt.main([self.Q, "--list"], backends={})
        self.assertEqual(rc, 0)
        self.assertEqual(len(json.loads(out.getvalue())), 3)


CASES = [(0, "rows"), (2, "rows"), (1, "row"), (0, "empty"), (3, "empty"), (0, "none"),
         (5, ">=5"), (4, ">=5"), (6, ">5"), (5, ">5"), (2, "<3"), (3, "<3"),
         (2, "==2"), (2, "=2"), (1, "==2"), (0, "whatever"), (1, "whatever")]


class TestParityWithPowerShell(unittest.TestCase):
    """One contract, two languages: the Python grade() must agree with the real Test-Expect."""
    def test_grade_matches_test_expect(self):
        pwsh = shutil.which("pwsh")
        if not pwsh:
            self.skipTest("pwsh not installed")
        src = os.path.join(HERE, "fixtures", "Test-Expect.ps1")
        cases = ";".join(f"Test-Expect -Rows {n} -Expect '{e}' -Ran $true" for n, e in CASES)
        ps = subprocess.run([pwsh, "-NoProfile", "-Command", f". '{src}'; {cases}"],
                            capture_output=True, text=True, check=True).stdout.split()
        py = [kqlhunt.grade(e, n) for n, e in CASES]
        self.assertEqual(py, ps)


if __name__ == "__main__":
    unittest.main()
