"""Read recorder liveness, independent of its possibly stale output-file marker."""

import json
import subprocess
import sys


def collect(runner=subprocess.run):
    try:
        result = runner(
            ["pgrep", "-f", "^gpu-screen-recorder"],
            capture_output=True,
            text=True,
            timeout=2,
            check=False,
        )
        if result.returncode not in (0, 1):
            raise ValueError(
                f"pgrep exited {result.returncode}: {result.stderr.strip()}"
            )
        return {"active": result.returncode == 0, "error": ""}
    except (OSError, subprocess.SubprocessError, ValueError) as error:
        return {"active": None, "error": f"Recording status unavailable: {error}"}


if __name__ == "__main__":
    result = collect()
    if result["error"]:
        print(
            json.dumps({"operation": "recording status", "error": result["error"]}),
            file=sys.stderr,
        )
    print(json.dumps(result), flush=True)
