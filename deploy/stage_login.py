#!/usr/bin/env python3
"""Stage an inactive system-root login payload; never install or activate it."""

import argparse
from contextlib import suppress
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import signal
import stat
import subprocess
import sys
import tempfile


class StageError(Exception):
    pass


UI_FILES = (
    "AuthScene.qml", "AuthStyle.qml", "PositionShift.qml", "StatusLabel.qml",
    "StartupIndicator.qml", "HarmonyMark.qml", "AuthButton.qml",
    "AuthIcon.qml", "AuthChoice.qml", "ChoiceRow.qml", "CredentialField.qml",
    "PowerMenu.qml", "PreviewPosition.qml", "PreviewSlider.qml",
)
LOGIN_FILES = ("Config.js", "DisplayScale.js", "Settings.qml", "GreeterController.qml", "SurfaceHost.qml",
               "PowerController.qml", "PowerPolicy.js", "OutputRefresh.qml", "OutputRefreshPolicy.js",
               "Session.qml", "Shell.qml")
PAM_SOURCE = ("integrations/pam/pam_harmony_first_login.c",
              "usr/share/harmony/build/pam_harmony_first_login.c", 0o644)
PAM_MODULE_ORIGIN = "generated/pam_harmony_first_login.so"
PAM_MODULE_DESTINATION = Path("usr/lib/harmony/login/pam_harmony_first_login.so")
PAM_SOURCE_LIMIT = 128 * 1024
PAM_BUILD_TIMEOUT = 30


def entries():
    result = [("greeter.qml", "usr/share/harmony/greeter.qml", 0o644)]
    result.extend((f"authui/{name}", f"usr/share/harmony/authui/{name}", 0o644)
                  for name in UI_FILES)
    result.extend((f"login/{name}", f"usr/share/harmony/login/{name}", 0o644)
                  for name in LOGIN_FILES)
    for name in ("PanelStyle.js", "PopupPalette.js", "ContentEntrance.qml"):
        result.append((f"components/{name}", f"usr/share/harmony/components/{name}", 0o644))
    for name in ("HarmonyOutlines.js", "dela-gothic-one-OFL.txt", "mochiy-pop-one-OFL.txt"):
        relative = f"harmony-panel/assets/symbols/{name}"
        result.append((relative, f"usr/share/harmony/{relative}", 0o644))
    result.extend((
        ("integrations/greetd/run-greeter.sh", "usr/lib/harmony/login/run-greeter", 0o755),
        ("integrations/greetd/run-ui.sh", "usr/lib/harmony/login/run-ui", 0o755),
        ("integrations/greetd/sway.conf", "etc/harmony/greeter.sway", 0o644),
        ("integrations/greetd/login-input.sway", "etc/harmony/login-input.sway", 0o644),
        ("integrations/greetd/greetd.toml", "usr/share/harmony/examples/greetd.toml", 0o644),
        ("config/login.example.json", "usr/share/harmony/examples/login.json", 0o644),
        ("docs/LOGIN.md", "usr/share/doc/harmony-login/README.md", 0o644),
        ("LICENSE", "usr/share/licenses/harmony-login/LICENSE", 0o644),
        ("NOTICE", "usr/share/licenses/harmony-login/NOTICE", 0o644),
    ))
    return result


def source_file(source, origin):
    local = source / origin
    if local.is_symlink() or not local.is_file() or not stat.S_ISREG(local.stat().st_mode):
        raise StageError(f"required regular source file missing: {origin}")
    if not local.resolve(strict=True).is_relative_to(source):
        raise StageError(f"source path escapes checkout: {origin}")
    return local


def plan(source, *, include_pam_source=False):
    result = []
    destinations = set()
    mappings = entries()
    if include_pam_source:
        mappings.append(PAM_SOURCE)
    for origin, destination, mode in mappings:
        relative = PurePosixPath(destination)
        if relative.is_absolute() or ".." in relative.parts or destination in destinations:
            raise StageError("invalid or duplicate system-payload destination")
        destinations.add(destination)
        local = source_file(source, origin)
        result.append((local, origin, relative, mode))
    return result


def read_pam_source(source):
    """Read just the PAM build input from the checkout, even without a greeter."""
    local = source_file(source.resolve(strict=True), PAM_SOURCE[0])
    with local.open("rb") as stream:
        return stream.read(PAM_SOURCE_LIMIT + 1)


def system_compiler():
    command = Path("/usr/bin/cc")
    try:
        executable = command.resolve(strict=True)
    except FileNotFoundError as error:
        raise StageError("first-login PAM requires a system C compiler at /usr/bin/cc") from error
    for directory in {*command.parents, *executable.parents}:
        metadata = directory.lstat()
        if not stat.S_ISDIR(metadata.st_mode) or metadata.st_uid != 0 or metadata.st_mode & 0o022:
            raise StageError(f"untrusted system compiler directory: {directory}")
    metadata = executable.stat()
    if (not executable.is_relative_to("/usr") or not stat.S_ISREG(metadata.st_mode)
            or metadata.st_uid != 0 or metadata.st_mode & 0o022 or not os.access(executable, os.X_OK)):
        raise StageError(f"untrusted system C compiler: {executable}")
    return executable


def pam_module_entry(data):
    """Compile trusted, already-read source bytes for an explicit PAM request."""
    if not 0 < len(data) <= PAM_SOURCE_LIMIT:
        raise StageError("first-login PAM source is empty or too large")
    compiler = system_compiler()
    temp_root = Path("/tmp")
    trusted_parent(temp_root)
    with tempfile.TemporaryDirectory(prefix="harmony-pam-", dir=temp_root) as workspace:
        directory = Path(workspace)
        source = Path(PAM_SOURCE[0]).name
        target = PAM_MODULE_DESTINATION.name
        (directory / source).write_bytes(data)
        os.utime(directory / source, (0, 0))
        command = [
            compiler, "-std=gnu17", "-O2", "-fPIC", "-fstack-protector-strong",
            "-D_FORTIFY_SOURCE=2", f"-ffile-prefix-map={workspace}=.", "-shared",
            "-Wl,-z,relro,-z,now,-z,noexecstack,-z,defs,--build-id=sha1",
            "-o", target, source, "-lpam",
        ]
        # Relative build paths and a fixed timestamp keep repeated builds stable.
        env = {"PATH": "/usr/bin", "LC_ALL": "C", "SOURCE_DATE_EPOCH": "0", "TMPDIR": workspace}
        with (directory / "compiler.log").open("w+b") as log:
            with subprocess.Popen(command, cwd=directory, env=env, stdin=subprocess.DEVNULL,
                                  stdout=log, stderr=subprocess.STDOUT, start_new_session=True) as process:
                try:
                    status = process.wait(timeout=PAM_BUILD_TIMEOUT)
                except BaseException as error:
                    # A driver can have an assembler or linker still running.
                    with suppress(ProcessLookupError):
                        os.killpg(process.pid, signal.SIGKILL)
                    if isinstance(error, subprocess.TimeoutExpired):
                        raise StageError(f"first-login PAM build timed out after {PAM_BUILD_TIMEOUT}s") from error
                    raise
            if status != 0:
                log.seek(0)
                diagnostic = log.read(8192).decode(errors="replace").strip()
                detail = f": {diagnostic}" if diagnostic else ""
                raise StageError(f"first-login PAM build failed (exit {status}); check system PAM headers and libraries{detail}")
        module = (directory / target).read_bytes()
        if not module.startswith(b"\x7fELF"):
            raise StageError("system compiler did not produce an ELF first-login PAM module")
    return PAM_MODULE_ORIGIN, PAM_MODULE_DESTINATION, module, 0o644


def trusted_parent(parent):
    """Require ancestors that another local UID cannot replace or populate."""
    for directory in (parent, *parent.parents):
        metadata = directory.lstat()
        if not stat.S_ISDIR(metadata.st_mode) or metadata.st_uid not in {0, os.geteuid()}:
            raise StageError("output ancestors must be directories owned by root or the current user")
        writable = metadata.st_mode & (stat.S_IWGRP | stat.S_IWOTH)
        sticky = metadata.st_mode & stat.S_ISVTX
        if writable and not sticky:
            raise StageError("output ancestors must not be writable by other users without sticky protection")


def stage(source, output):
    if os.geteuid() == 0:
        raise StageError("run login staging as an unprivileged user")
    source = source.resolve(strict=True)
    output = Path(os.path.abspath(output))
    if any(path.is_symlink() for path in (output, *output.parents)):
        raise StageError("output must not traverse symlinks")
    if output == source or output.is_relative_to(source) or source.is_relative_to(output):
        raise StageError("output must be outside the checkout")
    if os.path.lexists(output):
        raise StageError("output must not exist")
    trusted_parent(output.parent)
    inputs = plan(source, include_pam_source=True)
    manifest = {"schema_version": 1, "kind": "harmony-system-login", "active": False, "files": []}
    # Exclusive creation under trusted ancestors prevents another UID inserting
    # symlinks into the staged tree. Same-UID concurrent mutation is out of scope.
    output.mkdir(mode=0o700)
    try:
        for local, origin, relative, mode in inputs:
            target = output / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            for directory in (target.parent, *target.parent.parents):
                if directory == output:
                    break
                directory.chmod(0o755)
            with local.open("rb") as source_stream, target.open("xb") as target_stream:
                shutil.copyfileobj(source_stream, target_stream)
            target.chmod(mode)
            manifest["files"].append({"source": origin, "destination": str(relative),
                                      "mode": oct(mode), "sha256": hashlib.sha256(target.read_bytes()).hexdigest()})
        with (output / "manifest.json").open("x") as stream:
            json.dump(manifest, stream, indent=2)
            stream.write("\n")
        (output / "manifest.json").chmod(0o644)
        output.chmod(0o755)
    except BaseException:
        # Only this invocation created output, and it remained inaccessible to
        # other UIDs during assembly. Never clean a caller-provided directory.
        shutil.rmtree(output)
        raise
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        manifest = stage(args.source, args.output)
    except (StageError, OSError, RuntimeError) as error:
        print(f"stage-login: {error}", file=sys.stderr)
        return 2
    print(f"Staged {len(manifest['files'])} inactive system-login files in {args.output}; not installed or activated.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
