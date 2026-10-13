"""Exercise the installed Mixer wrapper with a closed, fake-only PATH."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


WRAPPER = Path.home() / ".local/bin/omarchy-launch-audio"


class MixerLaunchTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="mixer-launch-", dir="/tmp/opencode")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.calls = self.root / "calls"
        helper = self.root / "launch-or-focus-tui"
        helper.write_text('''#!/usr/bin/python3
import json, os, sys
with open(os.environ["CALLS"], "a") as log:
    log.write(json.dumps(sys.argv[1:]) + "\\n")
sys.exit(int(os.environ["HELPER_STATUS"]))
''')
        helper.chmod(0o700)
        self.env = os.environ | {
            "PATH": str(self.root),
            "HOME": str(self.root),
            "CALLS": str(self.calls),
            "HELPER_STATUS": "0",
        }
        self.env.pop("BASH_ENV", None)
        self.env.pop("ENV", None)

    def invoke(self, args, status=0):
        result = subprocess.run(
            [str(WRAPPER), *args],
            env=self.env | {"HELPER_STATUS": str(status)},
            capture_output=True, text=True, timeout=3,
        )
        self.assertEqual(result.returncode, status, result.stderr)
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        self.assertEqual(calls, [["wiremix", *args]], "Exactly one launch with intact arguments")

    def test_output_mixer_keeps_default_view(self):
        self.invoke([])

    def test_microphone_mixer_forwards_recording_view(self):
        self.invoke(["-v", "recording"])

    def test_helper_failure_propagates_without_retry(self):
        self.invoke(["-v", "recording"], status=7)


if __name__ == "__main__":
    unittest.main()
