import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from run_tests import failed_test, run


def event(status):
    return json.dumps({"structuredPayload": {"test": {
        "identifier": {"_value": "example()"},
        "testStatus": {"_value": status},
    }}})


class RunnerTests(unittest.TestCase):
    def test_only_failures_stop_the_run(self):
        for status in ("Success", "Skipped", "Expected Failure"):
            self.assertIsNone(failed_test(event(status).encode()))
        self.assertIsNone(failed_test(b"{}"))
        self.assertEqual(failed_test(event("Failure").encode()), "example()")

    def test_preserves_normal_exit_status(self):
        for status in (0, 65):
            self.assertEqual(run([sys.executable, "-c", f"exit({status})"]), status)

    def test_interrupts_on_split_failure_event_even_if_child_exits_cleanly(self):
        script = """
import signal, sys, time
signal.signal(signal.SIGINT, lambda *_: sys.exit(0))
with open(sys.argv[-1], "w") as stream:
    stream.write(sys.argv[1][:10])
    stream.flush()
    time.sleep(0.25)
    print(sys.argv[1][10:], file=stream, flush=True)
    time.sleep(3)
sys.exit(65)
"""
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "output"
            with patch.dict(os.environ, GITHUB_OUTPUT=str(output)):
                self.assertEqual(run([sys.executable, "-c", script, event("Failure")]), 1)
            self.assertEqual(output.read_text(), "interrupted=true\n")
