#!/usr/bin/env python3
"""System-login source files and the optional first-login PAM build."""

from contextlib import suppress
import os
from pathlib import Path
import signal
import stat
import subprocess
import tempfile


class StageError(Exception):
    pass


AUTH_FILES = (
    "AuthScene.qml", "AuthStyle.qml", "PositionShift.qml", "StatusLabel.qml",
    "StartupIndicator.qml", "HarmonyMark.qml", "AuthButton.qml",
    "AuthIcon.qml", "AuthChoice.qml", "ChoiceRow.qml", "CredentialField.qml",
    "PowerMenu.qml", "DisplayScale.js", "PowerController.qml", "PowerPolicy.js",
)
LOGIN_FILES = ("Config.js", "Settings.qml", "GreeterController.qml", "SurfaceHost.qml",
               "AccountDiscovery.qml", "OutputRefresh.qml", "OutputRefreshPolicy.js",
               "Session.qml", "Shell.qml")
PAM_SOURCE = Path("integrations/pam/pam_harmony_first_login.c")
PAM_MODULE_ORIGIN = "generated/pam_harmony_first_login.so"
PAM_MODULE_DESTINATION = Path("usr/lib/harmony/login/pam_harmony_first_login.so")
PAM_SOURCE_LIMIT = 128 * 1024
PAM_BUILD_TIMEOUT = 30

ARCH_LOGIN_AUTH = {
    "login": ("auth requisite pam_nologin.so", "auth include system-local-login"),
    "system-local-login": ("auth include system-login",),
    "system-login": (
        "auth required pam_shells.so",
        "auth requisite pam_nologin.so",
        "auth include system-auth",
    ),
    "system-auth": (
        "auth required pam_faillock.so preauth",
        "-auth [success=2 default=ignore] pam_systemd_home.so",
        "auth [success=1 default=bad] pam_unix.so try_first_pass nullok",
        "auth [default=die] pam_faillock.so authfail",
        "auth optional pam_permit.so",
        "auth required pam_env.so",
        "auth required pam_faillock.so authsucc",
    ),
}


def entries():
    result = [("greeter.qml", "usr/share/harmony/greeter.qml", 0o644)]
    result.extend((f"components/auth/{name}", f"usr/share/harmony/components/auth/{name}", 0o644)
                  for name in AUTH_FILES)
    result.extend((f"login/{name}", f"usr/share/harmony/login/{name}", 0o644)
                  for name in LOGIN_FILES)
    for name in ("PanelStyle.js", "PopupPalette.js", "ContentEntrance.qml"):
        result.append((f"components/{name}", f"usr/share/harmony/components/{name}", 0o644))
    for name in ("HarmonyOutlines.js", "dela-gothic-one-OFL.txt", "mochiy-pop-one-OFL.txt"):
        relative = f"components/assets/symbols/{name}"
        result.append((relative, f"usr/share/harmony/{relative}", 0o644))
    result.extend((
        ("integrations/greetd/run-greeter.sh", "usr/lib/harmony/login/run-greeter", 0o755),
        ("integrations/greetd/run-ui.sh", "usr/lib/harmony/login/run-ui", 0o755),
        ("login/discover-accounts.py", "usr/lib/harmony/login/discover-accounts", 0o644),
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


def load_entries(source):
    return [(origin, Path(destination), source_file(source, origin).read_bytes(), mode)
            for origin, destination, mode in entries()]


def read_pam_source(source):
    """Read just the PAM build input from the checkout, even without a greeter."""
    local = source_file(source, PAM_SOURCE)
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
        source = PAM_SOURCE.name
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
            raise StageError("ancestors must be directories owned by root or the current user")
        writable = metadata.st_mode & (stat.S_IWGRP | stat.S_IWOTH)
        sticky = metadata.st_mode & stat.S_ISVTX
        if writable and not sticky:
            raise StageError("ancestors must not be writable by other users without sticky protection")
