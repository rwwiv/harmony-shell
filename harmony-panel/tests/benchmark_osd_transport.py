"""Cold wrapper/IPC transport only: private resident, fake audio, no visible UI."""

import os
import shutil
import statistics
import subprocess
import tempfile
import time
from pathlib import Path

PANEL = Path(__file__).resolve().parents[1]
WRAPPER = Path.home() / ".local/bin/harmony-swayosd-client"
SOURCE = """import Quickshell
import Quickshell.Io
Scope {
    IpcHandler {
        target: "osd"
        function ready(): bool { return true; }
        function audio(direction: string, delta: int, monitor: string): string {
            return '{"ticket":1,"node":42}';
        }
        function confirm(ticket: int, level: real, muted: bool): string { return "shown"; }
        function admitV1(action: string, value: real, text: string, monitor: string): string { return "accepted"; }
    }
}
"""


def main():
    with tempfile.TemporaryDirectory(
        prefix="osd-bench-", dir="/tmp/opencode"
    ) as directory:
        root = Path(directory)
        config = root / ".config/quickshell/harmony-panel"
        config.mkdir(parents=True)
        (config / "shell.qml").write_text(SOURCE)
        (config / "osd_client.py").symlink_to(PANEL / "osd_client.py")
        # Resolve() in the Python router selects the original panel path. The
        # private client adapter replaces only that path, never the IPC payload.
        bin_dir = root / "bin"
        bin_dir.mkdir()
        qs = shutil.which("quickshell")
        adapter = bin_dir / "quickshell"
        adapter.write_text(
            f'#!/bin/sh\nshift 3\nexec "{qs}" ipc --path "$FIXTURE_CONFIG" "$@"\n'
        )
        adapter.chmod(0o755)
        reader = bin_dir / "wpctl"
        reader.write_text('#!/bin/sh\nprintf "Volume: 0.55\\n"\n')
        reader.chmod(0o755)
        for name in ("timeout", "mktemp", "rm", "python3"):
            (bin_dir / name).symlink_to(shutil.which(name))
        runtime = root / "runtime"
        runtime.mkdir(mode=0o700)
        env = os.environ | {
            "QT_QPA_PLATFORM": "offscreen",
            "XDG_RUNTIME_DIR": str(runtime),
            "XDG_CACHE_HOME": str(root / "cache"),
            "PATH": str(bin_dir),
            "HOME": str(root),
            "FIXTURE_CONFIG": str(config),
            "HARMONY_NATIVE_OSD": "1",
            "PYTHONDONTWRITEBYTECODE": "1",
        }
        env.pop("WAYLAND_DISPLAY", None)
        env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        with (root / "log").open("w+") as log:
            process = subprocess.Popen(
                [qs, "--path", str(config)],
                env=env,
                stdout=log,
                stderr=subprocess.STDOUT,
            )
            try:
                deadline = time.monotonic() + 5
                while time.monotonic() < deadline:
                    result = subprocess.run(
                        [
                            qs,
                            "ipc",
                            "--path",
                            str(config),
                            "call",
                            "--",
                            "osd",
                            "ready",
                        ],
                        env=env,
                        capture_output=True,
                        text=True,
                        timeout=2,
                        check=False,
                    )
                    if result.stdout.strip() == "true":
                        break
                    time.sleep(0.02)
                else:
                    raise RuntimeError(
                        "private benchmark resident did not become ready"
                    )
                samples = {"old": [], "fast": []}
                # Interleave variants to reduce CPU scheduling/thermal drift.
                for _ in range(30):
                    for label, enabled in (("old", "0"), ("fast", "1")):
                        start = time.perf_counter()
                        subprocess.run(
                            [str(WRAPPER), "--output-volume", "raise"],
                            env=env | {"HARMONY_OSD_FAST_PATH": enabled},
                            capture_output=True,
                            text=True,
                            timeout=3,
                            check=True,
                        )
                        samples[label].append((time.perf_counter() - start) * 1000)
                print(
                    "Private IPC transport surrogate only; fake audio/readback, no mapping or hardware."
                )
                for label, values in samples.items():
                    print(
                        f"{label}: n={len(values)} p50={statistics.median(values):.2f}ms p95={sorted(values)[28]:.2f}ms"
                    )
            finally:
                process.terminate()
                try:
                    process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait(timeout=3)


if __name__ == "__main__":
    main()
