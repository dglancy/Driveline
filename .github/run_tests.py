"""Stop the CI test run when Xcode reports a failed test."""

import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time


def failed_test(line):
    if b"testStatus" not in line:
        return None
    try:
        event = json.loads(line)
    except ValueError:
        return None

    test = event.get("structuredPayload", {}).get("test", {})
    if test.get("testStatus", {}).get("_value") == "Failure":
        return test.get("identifier", {}).get("_value") or test.get("name", {}).get("_value") or "Unknown test"
    return None


def run(command):
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / "events.json"
        path.touch()
        with path.open("rb") as events, subprocess.Popen(
            [*command, "-resultStreamPath", str(path)], stderr=subprocess.STDOUT
        ) as process:
            pending = b""
            while process.poll() is None:
                # Xcode can still be writing the last JSON event in this batch.
                *lines, pending = (pending + events.read()).split(b"\n")
                for line in lines:
                    name = failed_test(line)
                    if name:
                        print(f"Stopping after test failure: {name}", file=sys.stderr)
                        if "GITHUB_OUTPUT" in os.environ:
                            with open(os.environ["GITHUB_OUTPUT"], "a") as output:
                                print("interrupted=true", file=output)
                        process.send_signal(signal.SIGINT)
                        try:
                            process.wait(timeout=15)
                        except subprocess.TimeoutExpired:
                            process.kill()
                        return 1
                time.sleep(0.1)
            return process.returncode


if __name__ == "__main__":
    sys.exit(run(sys.argv[1:]))
