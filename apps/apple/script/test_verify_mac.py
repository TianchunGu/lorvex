#!/usr/bin/env python3
"""Exercise the real manifest profile and the runner's tool/failure boundaries."""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
ROOT = SCRIPT_DIR.parent
RUNNER = SCRIPT_DIR / "verify_mac.sh"


class MacManifestTests(unittest.TestCase):
    def test_mac_scope_prunes_clients_and_keeps_shared_contracts(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            shutil.copy2(ROOT / "Package.swift", root / "Package.swift")
            tests = root / "Tests/LorvexAppleTests"
            tests.mkdir(parents=True)
            fixtures = {
                "MacTests.swift": "@testable import LorvexApple\n",
                "SharedTests.swift": "import LorvexCore\n",
                "MixedTests.swift": "@testable import LorvexMobile\n",
                "AnnotatedTests.swift": "@preconcurrency import LorvexWatch\n",
                "MobileSourceTests.swift": "import Foundation\n",
                "MobileFixture.swift": "import LorvexCore\n",
            }
            for name, source in fixtures.items():
                (tests / name).write_text(source)

            def manifest(enabled):
                env = dict(os.environ)
                env["LORVEX_VERIFY_MAC_ONLY"] = "1" if enabled else "0"
                result = subprocess.run(
                    ["swift", "package", "--manifest-cache", "none", "dump-package"], cwd=root, env=env,
                    capture_output=True, text=True, check=True,
                )
                return json.loads(result.stdout)

            normal, mac = manifest(False), manifest(True)
            normal_targets = {t["name"]: t for t in normal["targets"]}
            mac_targets = {t["name"]: t for t in mac["targets"]}
            self.assertIn("LorvexMobile", normal_targets)
            self.assertIn("LorvexWatchApp", normal_targets)
            self.assertEqual(normal_targets["LorvexAppleTests"]["exclude"], [])
            self.assertTrue({"LorvexApple", "LorvexMCPHost", "LorvexWidgetBundle",
                             "LorvexCloudSync", "LorvexCoreServiceTests"} <= mac_targets.keys())
            self.assertTrue({"LorvexMobile", "LorvexMobileApp", "LorvexWatch",
                             "LorvexWatchApp", "LorvexWatchComplication"}.isdisjoint(mac_targets))
            self.assertEqual(mac_targets["LorvexAppleTests"]["exclude"],
                             ["AnnotatedTests.swift", "MixedTests.swift", "MobileSourceTests.swift"])
            self.assertEqual(mac_targets["LorvexCoreServiceTests"], normal_targets["LorvexCoreServiceTests"])
            for target in mac_targets.values():
                for dependency in target["dependencies"]:
                    for kind in ("byName", "target"):
                        if kind in dependency:
                            self.assertIn(dependency[kind][0], mac_targets)
            for product in mac["products"]:
                self.assertTrue(set(product["targets"]) <= mac_targets.keys())
            self.assertEqual(normal["dependencies"], mac["dependencies"])
            (tests / "MixedTests.swift").write_text("import LorvexCore\n")
            (tests / "AddedClientTests.swift").write_text("import LorvexMobile\n")
            refreshed = {t["name"]: t for t in manifest(True)["targets"]}
            self.assertNotIn("MixedTests.swift", refreshed["LorvexAppleTests"]["exclude"])
            self.assertIn("AddedClientTests.swift", refreshed["LorvexAppleTests"]["exclude"])


class MacRunnerTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="mac verification ")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.bin = self.root / "products"
        self.tools = self.root / "tools"
        self.tools.mkdir()
        self.record = self.root / "commands.jsonl"
        tables = self.bin / "sample.bundle/en.lproj"
        tables.mkdir(parents=True)
        (tables / "Localizable.strings").write_text('"sample" = "sample";')
        for name in ("LorvexAppleTests", "LorvexCoreServiceTests"):
            binary = self.bin / f"{name}.xctest/Contents/MacOS/{name}"
            binary.parent.mkdir(parents=True)
            binary.touch()
        self.developer = self.root / "Developer"
        helper = self.developer / "Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper"
        self.write_tool(helper, "helper")
        self.write_tool(self.tools / "swift", "swift")
        uname = self.tools / "uname"
        uname.write_text("#!/bin/sh\nprintf 'Darwin\\n'\n")
        uname.chmod(0o755)
        self.env = dict(os.environ, PATH=f"{self.tools}:{os.environ['PATH']}",
                        DEVELOPER_DIR=str(self.developer), MAC_TEST_BIN=str(self.bin),
                        MAC_TEST_RECORD=str(self.record), LORVEX_JOBS="2")

    def write_tool(self, path, tool):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(f'''#!/usr/bin/env python3
import json,os,sys
from pathlib import Path
args=sys.argv[1:]
stage={tool!r}
if stage=='swift':
    if '--show-bin-path' in args: stage='bin-path'
    elif args[0]=='package' and 'dump-package' in args: stage='scope'
    elif args[0]=='build': stage='build'
    elif Path.cwd().name=='core': stage='core'
    else: stage='xctest'
with open(os.environ['MAC_TEST_RECORD'],'a') as f:
    f.write(json.dumps(dict(stage=stage,args=args,profile=os.getenv('LORVEX_VERIFY_MAC_ONLY'))) + '\\n')
if os.getenv('MAC_TEST_FAIL')==stage: sys.exit(17)
component=Path(args[args.index('--test-bundle-path')+1]).name if stage=='helper' else stage
if component in os.getenv('MAC_TEST_EMPTY_COMPONENTS','').split(','):
    if stage=='xctest':
        print('warning: No matching test cases were run')
        sys.exit(0)
    sys.exit(69)
if stage=='bin-path': print(os.environ['MAC_TEST_BIN'])
if stage=='scope': print('{{}}')
''')
        path.chmod(0o755)

    def run_runner(self, *arguments, **environment):
        result = subprocess.run(["/bin/bash", str(RUNNER), *arguments],
                                env=dict(self.env, **environment), capture_output=True, text=True)
        calls = [json.loads(line) for line in self.record.read_text().splitlines()] if self.record.exists() else []
        return result, calls

    def test_full_mac_run_and_core_forward_scope_and_locale(self):
        result, calls = self.run_runner("--core", "--filter", "WorkSession|CalendarGrid")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([c["stage"] for c in calls],
                         ["build", "bin-path", "xctest", "helper", "helper", "core"])
        self.assertTrue(all(c["profile"] == "1" for c in calls))
        for call in calls[:3]:
            self.assertIn("--manifest-cache", call["args"])
            self.assertIn("none", call["args"])
        for call in calls[2:5]:
            self.assertIn("WorkSession|CalendarGrid", call["args"])
        for call in calls[3:5]:
            self.assertIn("en_US", call["args"])
            self.assertIn("(en)", call["args"])

    def test_default_empty_arrays_work_with_system_bash(self):
        result, calls = self.run_runner("--system-locale")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(sum(c["stage"] == "helper" for c in calls), 2)
        self.assertFalse(any("-AppleLocale" in c["args"] for c in calls))
        self.assertNotIn("core", [c["stage"] for c in calls])

    def test_scope_print_builds_and_runs_nothing(self):
        result, calls = self.run_runner("--print-scope")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([c["stage"] for c in calls], ["scope"])

    def test_filter_can_match_only_one_test_bundle(self):
        result, calls = self.run_runner("--filter", "MainWindowLayoutTests",
                                       MAC_TEST_EMPTY_COMPONENTS="xctest,LorvexCoreServiceTests")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(sum(c["stage"] == "helper" for c in calls), 2)

    def test_empty_filter_and_unfiltered_empty_component_fail(self):
        result, calls = self.run_runner("--core", "--filter", "MissingTests",
            MAC_TEST_EMPTY_COMPONENTS="xctest,LorvexCoreServiceTests,LorvexAppleTests")
        self.assertEqual(result.returncode, 69, result.stderr)
        self.assertNotIn("core", [c["stage"] for c in calls])
        self.record.unlink()
        result, calls = self.run_runner(MAC_TEST_EMPTY_COMPONENTS="LorvexCoreServiceTests")
        self.assertEqual(result.returncode, 69, result.stderr)
        self.assertEqual([c["stage"] for c in calls], ["build", "bin-path", "xctest", "helper"])

    def test_failed_stage_stops_before_later_tests(self):
        for stage, expected in (("build", ["build"]),
                                ("xctest", ["build", "bin-path", "xctest"]),
                                ("helper", ["build", "bin-path", "xctest", "helper"])):
            with self.subTest(stage=stage):
                self.record.unlink(missing_ok=True)
                result, calls = self.run_runner("--core", MAC_TEST_FAIL=stage)
                self.assertEqual(result.returncode, 17, result.stderr)
                self.assertEqual([c["stage"] for c in calls], expected)

    def test_invalid_arguments_and_jobs_start_no_build(self):
        for arguments, environment in ((("--unknown",), {}), (("--filter",), {}),
                                        ((), {"LORVEX_JOBS": "0"})):
            with self.subTest(arguments=arguments, environment=environment):
                result, calls = self.run_runner(*arguments, **environment)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(calls, [])


if __name__ == "__main__":
    unittest.main()
