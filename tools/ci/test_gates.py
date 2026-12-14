"""Regression tests for tools/ci/gates.py and tools/ci.sh (RL-4, RL-5, RL-7, RL-8, RL-9).
Run: python3 -I tools/ci/test_gates.py   (tools/ci.sh runs it as its first step)"""
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gates  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
BASE = {"cold_first_ms": 300, "warm_first_ms": 400, "cold_content_ms": 500, "warm_content_ms": 450}


def launch_log(cold=3, warm=8, content=480.0, missing=0):
    rows = ["prime init=10 firstFrame=300 dataReady=400 contentFrame=480"]
    rows += [f"cold init=10 firstFrame=290 dataReady=400 contentFrame={content}" for _ in range(cold)]
    rows += [f"warm init=10 firstFrame=380 dataReady=400 contentFrame={content - 60}" for _ in range(warm)]
    rows += ["warm MISSING (run 123)"] * missing
    return "\n".join(rows)


class LaunchGate(unittest.TestCase):
    def test_passes_within_budget(self):
        ok, lines = gates.launch(launch_log(), BASE, 3, 8)
        self.assertTrue(ok, lines)
        self.assertIn("cold content 480 ms (base 500)", lines[0])

    def test_content_regression_fails_even_when_first_frame_is_fine(self):
        # RL-5: a store-open regression only moves contentFrame.
        ok, _ = gates.launch(launch_log(content=900), BASE, 3, 8)
        self.assertFalse(ok)

    def test_missing_launch_fails(self):
        # RL-7: a crashed or silent launch is a failure, not a repeat of the previous sample.
        ok, lines = gates.launch(launch_log(warm=7, missing=1), BASE, 3, 8)
        self.assertFalse(ok)
        self.assertIn("missing 1", lines[0])

    def test_too_few_samples_fail(self):
        ok, _ = gates.launch(launch_log(cold=2), BASE, 3, 8)
        self.assertFalse(ok)

    def test_no_baseline_fails(self):
        ok, _ = gates.launch(launch_log(), {}, 3, 8)
        self.assertFalse(ok)


class ReleaseArgsGate(unittest.TestCase):
    def test_live_store_passes(self):
        self.assertTrue(gates.release_args(launch_log() + "\nprobe store=live init=1 firstFrame=2 contentFrame=3")[0])

    def test_sample_store_fails(self):
        # RL-12: a Release build that honours -useSampleData fails CI.
        self.assertFalse(gates.release_args(launch_log() + "\nprobe store=sample init=1 firstFrame=2 contentFrame=3")[0])

    def test_missing_probe_fails(self):
        self.assertFalse(gates.release_args(launch_log())[0])
        self.assertFalse(gates.release_args("probe MISSING (run 1)")[0])


class CountGates(unittest.TestCase):
    def test_unit_all_bundles(self):
        log = "✔ Test run with 46 tests in 7 suites passed after 0.1 seconds.\n" * 9
        self.assertTrue(gates.unit(log, 9)[0])

    def test_unit_empty_bundle_fails(self):
        # RL-9: a bundle that runs 0 tests no longer passes.
        log = "✔ Test run with 46 tests in 7 suites passed after 0.1 seconds.\n" \
              "✔ Test run with 0 tests in 0 suites passed after 0.0 seconds.\n"
        self.assertFalse(gates.unit(log, 2)[0])

    def test_unit_missing_bundle_fails(self):
        log = "✔ Test run with 46 tests in 7 suites passed after 0.1 seconds.\n" * 8
        self.assertFalse(gates.unit(log, 9)[0])

    def test_unit_failure_fails(self):
        log = "✘ Test run with 46 tests in 7 suites failed after 0.1 seconds with 1 issue.\n"
        self.assertFalse(gates.unit(log, 1)[0])

    def test_ui_exact_count(self):
        log = "Test Case '-[CalUITests.A testX]' passed (1.0 seconds).\n" * 44
        self.assertTrue(gates.ui(log, 44)[0])
        self.assertFalse(gates.ui(log, 48)[0])  # a suite renamed away runs fewer tests
        self.assertFalse(gates.ui("", 44)[0])

    def test_release_warnings_fail_and_are_listed(self):
        log = "/x/A.swift:3:1: warning: unused variable\n/x/A.swift:3:1: warning: unused variable\n" \
              "appintentsmetadataprocessor: warning: No AppIntents.framework\n"
        ok, lines = gates.warnings(log)
        self.assertFalse(ok)
        self.assertEqual(lines[0], "release warnings: 1")
        self.assertIn("unused variable", lines[1])
        self.assertTrue(gates.warnings("note: fine\n")[0])


class CIScript(unittest.TestCase):
    """tools/ci.sh with CI_FAKE=1: every step is a short sleep, no simulator, no Xcode."""

    def run_ci(self, *args, interrupt_after=None, logs=None):
        logs = logs or tempfile.mkdtemp()
        env = dict(os.environ, CI_FAKE="1", CI_LOGS=logs)
        p = subprocess.Popen(["zsh", os.path.join(ROOT, "tools/ci.sh"), *args], env=env,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if interrupt_after is not None:
            time.sleep(interrupt_after)
            p.send_signal(signal.SIGINT)
        out, _ = p.communicate(timeout=120)
        return p.returncode, out, logs

    def test_ctrl_c_stops_the_run(self):
        # RL-4: one Ctrl-C stops CI (exit 130) instead of running every remaining step.
        code, out, _ = self.run_ci(interrupt_after=1.5)
        self.assertEqual(code, 130, out)
        self.assertNotIn("CI: ALL", out)
        self.assertLessEqual(out.count(" PASS ") + out.count(" FAIL "), 2, out)

    def test_keep_logs(self):
        # RL-8: --keep-logs is a real option; the previous run's logs are moved aside, not wiped.
        code, out, logs = self.run_ci("--skip-ui", "--skip-perf")
        self.assertEqual(code, 0, out)
        open(os.path.join(logs, "marker.log"), "w").write("x")
        code, out, _ = self.run_ci("--skip-ui", "--skip-perf", "--keep-logs", logs=logs)
        self.assertEqual(code, 0, out)
        self.assertFalse(os.path.exists(os.path.join(logs, "marker.log")))
        kept = [d for d in os.listdir(os.path.dirname(logs)) if d.startswith(os.path.basename(logs) + "-")]
        self.assertTrue(any(os.path.exists(os.path.join(os.path.dirname(logs), d, "marker.log")) for d in kept), out)

    def test_unknown_option(self):
        code, out, _ = self.run_ci("--nope")
        self.assertEqual(code, 2, out)

    def test_ui_skipped_after_failed_debug_build(self):
        # RL-9: a failed debug build doesn't let ui-smoke run on stale products and print PASS.
        logs = tempfile.mkdtemp()
        env = dict(os.environ, CI_FAKE="1", CI_LOGS=logs, CI_FAKE_FAIL="debug-build")
        out = subprocess.run(["zsh", os.path.join(ROOT, "tools/ci.sh"), "--skip-perf"], env=env,
                             capture_output=True, text=True, timeout=120).stdout
        self.assertRegex(out, r"ui-smoke\s+FAIL.*skipped")
        self.assertRegex(out, r"app-tests\s+FAIL.*skipped")


if __name__ == "__main__":
    unittest.main(verbosity=1)
