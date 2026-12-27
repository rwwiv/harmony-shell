"""Stage package-owned files only, without installer transactions or activation."""

import argparse
from pathlib import Path, PurePosixPath
import stat

from install import InstallError
import install_login
import stage


SOURCE = Path(__file__).resolve().parents[1]
SHARE = "/usr/share/harmony"
HELPERS = "/usr/lib/harmony"
PACKAGE_ENTRYPOINTS = {*stage.ENTRYPOINTS, "dmenu/Launcher.qml"}
# Package upgrades replace QML a file at a time. FileView data watchers are separate.
DISABLE_QML_RELOAD = b"//@ pragma Env QS_DISABLE_FILE_WATCHER = 1\n"

# Adapt references to package-owned files. User paths (settings,
# state, and external helpers such as keylight-ctl) must not be rewritten.
PYTHON_SHARE_DEFAULT = 'Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "harmony"'
PATH_REPLACEMENTS = {
    "bin/harmony-config": {'Path.home() / ".local/share/harmony"': f'Path("{SHARE}")'},
    "bin/harmony-ipc": {"$HOME/.local/share/harmony": SHARE},
    "bin/harmony-lock": {
        "$HOME/.local/share/harmony": SHARE,
        "runtime=quickshell": "runtime=/usr/bin/quickshell",
    },
    "config/harmony/settings.jsonc": {
        '"./settings.schema.json"': f'"file://{SHARE}/examples/settings.schema.json"',
    },
    "dmenu/launcher_cli.py": {PYTHON_SHARE_DEFAULT: f'"{SHARE}"'},
    "harmony-panel/RuntimePaths.js": {
        '(dataHome || home + "/.local/share").replace(/\\/+$/, "") + "/harmony"': f'"{SHARE}"',
        'home + "/.local/lib/harmony/harmony-panel"': f'"{HELPERS}/harmony-panel"',
    },
    "harmony-panel/TunnelsState.qml": {
        'Quickshell.env("HOME") + "/.local/bin/tunnelctl"': '"/usr/bin/tunnelctl"',
    },
    "lock/FingerprintAuth.qml": {
        'Quickshell.env("HOME") + "/.local/lib/harmony/lock/fingerprint-auth"': f'"{HELPERS}/lock/fingerprint-auth"',
    },
    "systemd/harmony-polkit.service": {
        "%h/.local/share/harmony": SHARE,
        "/usr/bin/env quickshell": "/usr/bin/quickshell",
    },
    "systemd/harmony-shell.service": {
        "%h/.local/share/harmony": SHARE,
        "%h/.local/lib/harmony": HELPERS,
    },
}


def package_path(path):
    parts = path.parts
    if parts[0] in {"share", "lib", "bin"}:
        return PurePosixPath("usr", path)
    if parts[:2] == ("config", "harmony"):
        return PurePosixPath("usr/share/harmony/examples", *parts[2:])
    if parts[:2] == ("templates", "systemd"):
        return PurePosixPath("usr/lib/systemd/user", *parts[2:])
    if parts[0] == "integrations":
        return PurePosixPath("usr/share/harmony", path)
    raise stage.StageError(f"no package destination for {path}")


def package_data(entry):
    data = entry.source.read_bytes()
    for old, new in PATH_REPLACEMENTS.get(entry.origin, {}).items():
        if old.encode() not in data:
            raise stage.StageError(f"{entry.origin}: expected package path reference {old!r}")
        data = data.replace(old.encode(), new.encode())
    if entry.origin in PACKAGE_ENTRYPOINTS:
        data = DISABLE_QML_RELOAD + data
    return data


def write(root, path, data, mode=0o644):
    target = root / path
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open("xb") as stream:
        stream.write(data)
    target.chmod(mode)


def stage_shell(root):
    entries = stage.plan(SOURCE)
    origins = {entry.origin for entry in entries}
    if missing_entrypoints := PACKAGE_ENTRYPOINTS - origins:
        raise stage.StageError(f"missing packaged QML entrypoints: {', '.join(sorted(missing_entrypoints))}")
    missing = PATH_REPLACEMENTS.keys() - origins
    if missing:
        raise stage.StageError(f"missing package path overrides: {', '.join(sorted(missing))}")
    for entry in entries:
        mode = 0o755 if entry.source.stat().st_mode & stat.S_IXUSR else 0o644
        write(root, package_path(entry.destination), package_data(entry), mode)
        if entry.origin in stage.LOCK_PAM_EXAMPLES:
            write(root, Path("etc/pam.d") / entry.source.name, entry.source.read_bytes())
    for name in ("LICENSE", "NOTICE"):
        write(root, Path("usr/share/licenses/harmony-shell") / name, (SOURCE / name).read_bytes())


def stage_sddm(root):
    for entry in install_login.preflight(root, SOURCE):
        write(root, entry["path"], entry["data"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", choices=("shell", "sddm"))
    parser.add_argument("pkgdir", type=Path)
    args = parser.parse_args()
    try:
        root = args.pkgdir.resolve(strict=True)
        if not root.is_dir() or any(root.iterdir()):
            raise stage.StageError(f"package root must be an empty directory: {root}")
        if args.package == "shell":
            stage_shell(root)
        else:
            stage_sddm(root)
    except (OSError, stage.StageError, InstallError) as error:
        parser.exit(2, f"stage-arch: {error}\n")


if __name__ == "__main__":
    main()
