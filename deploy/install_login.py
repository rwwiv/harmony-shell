#!/usr/bin/env python3
"""Install system-login files only, with guarded backups and no service control."""

import argparse
import json
import math
import os
from pathlib import Path
import pwd
import re
import sys

import install as transaction
import stage
import stage_login


BACKUPS = Path("var/lib/harmony/login-backups")
KIND = "harmony-system-login-install"
GENERATED = {stage_login.PAM_MODULE_ORIGIN: stage_login.PAM_MODULE_DESTINATION,
             "generated/login.json": Path("etc/harmony/login.json"),
             "generated/greetd.toml": Path("etc/greetd/config.toml"),
             "generated/greetd.pam": Path("etc/pam.d/greetd")}
COMMANDS = ("sway", "swaymsg", "greetd", "uwsm", "Hyprland", "timeout", "busctl", "gdbus", "systemd-cat")
SYSTEM_RUNTIME = "/usr/bin/quickshell"
PRIVATE_RUNTIME = "/opt/quickshell-greetd/bin/quickshell"
RUNTIMES = (SYSTEM_RUNTIME, PRIVATE_RUNTIME)
PAM_STOCK = (
    "auth required pam_securetty.so",
    "auth requisite pam_nologin.so",
    "auth include system-local-login",
    "account include system-local-login",
    "session include system-local-login",
)
PAM_AUTH_BASE = {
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
# Preserve the recognized Arch auth policy, adding only an alternative verifier.
# Fingerprint success skips homed, unix and authfail, not the preceding gates or
# trailing environment/lockout handling. Account/session includes stay dynamic.
PAM_FINGERPRINT_AUTH = (
    *PAM_AUTH_BASE["system-login"][:2],
    PAM_AUTH_BASE["system-auth"][0],
    "auth [success=3 default=ignore] pam_fprintd.so max-tries=3 timeout=-1",
    *PAM_AUTH_BASE["system-auth"][1:],
)
PAM_FINGERPRINT = (*PAM_STOCK[:2], *PAM_FINGERPRINT_AUTH, *PAM_STOCK[3:])
PAM_FINGERPRINT_NOTE = "# Harmony auth profile: recheck --fingerprint after system PAM auth policy changes."
FIRST_LOGIN = "/" + str(stage_login.PAM_MODULE_DESTINATION)
FIRST_LOGIN_SESSION = f"session optional {FIRST_LOGIN}"
# This opt-in profile is for local password accounts. Do not treat a null
# password or an alternate homed credential as evidence of a password login.
PAM_FIRST_AUTH = (
    *PAM_FINGERPRINT_AUTH[:3],
    f"auth [success=ignore default=1] {FIRST_LOGIN} check",
    "auth [success=3 default=ignore] pam_fprintd.so max-tries=3 timeout=-1",
    "auth [success=1 default=bad] pam_unix.so try_first_pass",
    "auth [default=die] pam_faillock.so authfail",
    f"auth optional {FIRST_LOGIN} password",
    *PAM_AUTH_BASE["system-auth"][-3:],
)
PAM_FIRST = (*PAM_STOCK[:2], *PAM_FIRST_AUTH, *PAM_STOCK[3:], FIRST_LOGIN_SESSION)


def destination_for(origin):
    mappings = {source: Path(destination) for source, destination, _ in stage_login.entries()}
    return GENERATED.get(str(origin), mappings.get(str(origin)))


def restore_destination_for(origin):
    current = destination_for(origin)
    if current is not None:
        return current
    parts = origin.parts
    if len(parts) == 2 and (
        (parts[0] == "authui" and origin.name in stage.LEGACY_AUTH_FILES)
        or (parts[0] == "login" and origin.name in stage.LEGACY_AUTH_DEPENDENCIES)
    ):
        return Path("usr/share/harmony", origin)
    if parts[:3] == ("harmony-panel", "assets", "symbols") and len(parts) == 4 and origin.name in {
        "HarmonyOutlines.js", "dela-gothic-one-OFL.txt", "mochiy-pop-one-OFL.txt",
    }:
        return Path("usr/share/harmony", origin)
    return None


def safe_target(root, target, directory=False):
    transaction.safe_path(target, directory=directory)
    owner = 0 if root == Path("/") else os.geteuid()
    transaction.check(target.is_relative_to(root), "destination escapes install root")
    for path in (target, *target.parents):
        if not path.is_relative_to(root):
            break
        try:
            metadata = path.lstat()
        except FileNotFoundError:
            continue
        transaction.check(metadata.st_uid == owner, f"unexpected destination owner: {path}")
        transaction.check(not metadata.st_mode & 0o022, f"writable destination or ancestor: {path}")


def require_account(username, purpose):
    transaction.check(bool(username), f"{purpose} account is required")
    transaction.check(purpose != "login" or username != "greeter", "login account must not be the greeter service account")
    try:
        account = pwd.getpwnam(username)
    except KeyError as error:
        raise transaction.InstallError(f"{purpose} account does not exist") from error
    transaction.check(account.pw_uid != 0, f"{purpose} account must not be root")
    return account


def host_dependencies(quickshell):
    missing = [name for name in COMMANDS if not os.access(Path("/usr/bin") / name, os.X_OK)]
    for name in COMMANDS:
        print(f"system-login: {name}: {'MISSING' if name in missing else 'available'}")
    transaction.check(not missing, "missing system-login dependencies; install them through the OS package manager")
    runtime = Path(quickshell)
    safe_target(Path("/"), runtime)
    transaction.check(runtime.is_file() and os.access(runtime, os.X_OK), f"missing executable: {runtime}")
    print(f"system-login: Quickshell runtime: {runtime}")
    require_account("greeter", "greeter")
    transaction.check(Path("/etc/pam.d/greetd").is_file(), "greetd PAM configuration is missing")
    print("system-login: unpatched Quickshell 0.3.2 has a known greeter retry/account-switch bug (docs/LOGIN.md).")


def keyring_hook(tokens):
    return bool(tokens and tokens[0] in ("auth", "-auth", "session", "-session")
                and any(Path(token).name == "pam_gnome_keyring.so" for token in tokens))


def pam_stack(data, purpose):
    transaction.check(len(data) <= 65536, "greetd PAM configuration is too large")
    lines = data.decode("utf-8").splitlines(keepends=True)
    parsed = [line.split("#", 1)[0].split() for line in lines]
    base = [tokens for tokens in parsed if tokens and not keyring_hook(tokens)]
    profile = ("password-first" if base == [line.split() for line in PAM_FIRST]
               else "fingerprint" if base == [line.split() for line in PAM_FINGERPRINT] else None)
    transaction.check(profile or base == [line.split() for line in PAM_STOCK],
                      f"custom greetd PAM stack requires manual {purpose} integration")
    auth_anchor = PAM_FINGERPRINT_AUTH[-1].split() if profile else PAM_STOCK[2].split()
    for phase, options in (("auth", []), ("session", ["auto_start"])):
        anchor = auth_anchor if phase == "auth" else PAM_STOCK[-1].split()
        anchors = [index for index, tokens in enumerate(parsed) if tokens == anchor]
        transaction.check(len(anchors) == 1, "custom greetd PAM anchors require manual review")
        hooks = [index for index, tokens in enumerate(parsed)
                 if keyring_hook(tokens) and tokens[0].lstrip("-") == phase]
        if hooks:
            tokens = parsed[hooks[0]]
            transaction.check(len(hooks) == 1 and hooks[0] > anchors[0]
                              and [tokens[0].lstrip("-"), *tokens[1:]]
                              == [phase, "optional", "pam_gnome_keyring.so", *options],
                              "existing keyring PAM hooks require manual review")
    return lines, parsed, profile, auth_anchor


def keyring_pam(data):
    """Add optional keyring hooks only to a recognized existing greetd stack."""
    lines, parsed, _, auth_anchor = pam_stack(data, "keyring")
    insertions = []
    for phase, options in (("auth", []), ("session", ["auto_start"])):
        anchor_tokens = auth_anchor if phase == "auth" else PAM_STOCK[-1].split()
        anchors = [index for index, tokens in enumerate(parsed)
                   if tokens == anchor_tokens]
        anchor = anchors[0]
        hooks = [index for index, tokens in enumerate(parsed)
                 if keyring_hook(tokens) and tokens[0].lstrip("-") == phase]
        if hooks:
            continue
        newline = "\r\n" if lines[anchor].endswith("\r\n") else "\n"
        hook = f"-{phase:<10} optional    pam_gnome_keyring.so"
        if options:
            hook += " " + " ".join(options)
        insertions.append((anchor, hook + newline))
    for anchor, hook in sorted(insertions, reverse=True):
        if not lines[anchor].endswith("\n"):
            lines[anchor] += "\n"
        lines.insert(anchor + 1, hook)
    return "".join(lines).encode("utf-8")


def fingerprint_pam(data, enabled):
    lines, parsed, profile, _ = pam_stack(data, "fingerprint")
    if profile == (enabled or None):
        return data
    if not profile:
        indices = [index for index, tokens in enumerate(parsed) if tokens == PAM_STOCK[2].split()]
    else:
        indices = [index for index, tokens in enumerate(parsed)
                   if tokens and tokens[0].lstrip("-") == "auth" and not keyring_hook(tokens)][2:]
    if profile == "password-first":
        indices.append(parsed.index(FIRST_LOGIN_SESSION.split()))
    replacement = (PAM_FIRST_AUTH if enabled == "password-first" else PAM_FINGERPRINT_AUTH
                   if enabled else (PAM_STOCK[2],))
    first = indices[0]
    newline = "\r\n" if lines[first].endswith("\r\n") else "\n"
    for index in indices:
        # Keep inline and standalone administrator comments, including on disable.
        _, separator, comment = lines[index].partition("#")
        lines[index] = "#" + comment.rstrip("\r\n") + newline if separator else ""
    if enabled and not profile:
        lines[first] += PAM_FINGERPRINT_NOTE + newline
    elif not enabled and first > 0 and lines[first - 1].rstrip("\r\n") == PAM_FINGERPRINT_NOTE:
        lines[first - 1] = ""
    lines[first] += "".join(line + newline for line in replacement)
    text = "".join(lines)
    if enabled == "password-first":
        if not text.endswith("\n"):
            text += newline
        text += FIRST_LOGIN_SESSION + newline
    return text.encode("utf-8")


def fingerprint_dependencies(root):
    module = root / "usr/lib/security/pam_fprintd.so"
    safe_target(root, module)
    transaction.check(module.is_file(), "install fprintd before enabling fingerprint authentication")
    for name, expected in PAM_AUTH_BASE.items():
        target = root / "etc/pam.d" / name
        safe_target(root, target)
        data, _ = transaction.read_file(target)
        transaction.check(len(data) <= 65536, f"PAM policy is too large: {name}")
        rows = [line.split("#", 1)[0].split() for line in data.decode("utf-8").splitlines()]
        transaction.check(all(not row or row[0] in ("auth", "-auth", "account", "-account",
                                                   "password", "-password", "session", "-session")
                              for row in rows), f"unsupported PAM include syntax: {name}")
        auth = [row for row in rows if row and row[0].lstrip("-") == "auth"]
        transaction.check(auth == [line.split() for line in expected],
                          f"custom {name} auth policy requires manual fingerprint integration")


def pam_entries(root, fingerprint=None, gnome_keyring=False):
    if fingerprint:
        fingerprint_dependencies(root)
    if gnome_keyring:
        module = root / "usr/lib/security/pam_gnome_keyring.so"
        safe_target(root, module)
        transaction.check(module.is_file(), "install GNOME Keyring before enabling its PAM integration")
    target = root / GENERATED["generated/greetd.pam"]
    safe_target(root, target)
    transaction.check(target.is_file(), "greetd PAM configuration is missing")
    data, mode = transaction.read_file(target)
    if fingerprint is not None:
        data = fingerprint_pam(data, fingerprint or None)
    if gnome_keyring:
        data = keyring_pam(data)
    return [("generated/greetd.pam", GENERATED["generated/greetd.pam"], data, mode)]


def load_entries(source, payload, *, pam_source=None):
    if payload is None:
        return [(origin, Path(destination), local.read_bytes(), mode)
                for local, origin, destination, mode in stage_login.plan(source)]
    transaction.safe_path(payload, directory=True)
    manifest = json.loads(transaction.read_file(payload / "manifest.json")[0])
    transaction.check(manifest.get("schema_version") == 1
                      and manifest.get("kind") == "harmony-system-login"
                      and manifest.get("active") is False, "invalid system-login payload manifest")
    expected = {origin: (Path(destination), mode) for origin, destination, mode in stage_login.entries()}
    required = set(expected)
    origin, destination, mode = stage_login.PAM_SOURCE
    expected[origin] = (Path(destination), mode)
    if pam_source is not None:
        required.add(origin)
    seen = set()
    listed = {"manifest.json"}
    result = []
    for entry in manifest["files"]:
        origin = str(transaction.relative(entry["source"]))
        destination = transaction.relative(entry["destination"])
        mode = int(entry["mode"], 8)
        transaction.check(origin not in seen and expected.get(origin) == (Path(destination), mode),
                          "invalid system-login payload mapping")
        seen.add(origin)
        listed.add(str(destination))
        data, actual_mode = transaction.read_file(payload / destination)
        transaction.check(actual_mode == mode and transaction.metadata(data, mode)["sha256"] == entry["sha256"],
                          "system-login payload hash/mode mismatch")
        if origin == stage_login.PAM_SOURCE[0]:
            if pam_source is not None:
                transaction.check(data == pam_source,
                                  "staged PAM source differs from installer checkout")
        else:
            result.append((origin, Path(destination), data, mode))
    transaction.check(required <= seen, "system-login payload is incomplete")
    actual = {"manifest.json"}
    for directory, directories, files in os.walk(payload, followlinks=False):
        for name in directories:
            transaction.safe_path(Path(directory) / name, directory=True)
        for name in files:
            path = Path(directory) / name
            transaction.safe_path(path)
            actual.add(path.relative_to(payload).as_posix())
    transaction.check(actual == listed, "system-login payload has unlisted or missing files")
    return result


def with_scaling_owner(policy, owner):
    """Explicit configuration migration; never reinterpret content overrides."""
    transaction.check(owner in ("content", "compositor"), "invalid scaling owner")
    transaction.check(isinstance(policy, dict) and type(policy.get("schemaVersion")) in (int, float)
                      and policy["schemaVersion"] == 1,
                      "invalid login configuration for scaling migration")
    value = policy.get("scaling", {})
    transaction.check(isinstance(value, dict)
                      and set(value) <= {"owner", "mode", "referenceDpi", "factor", "outputs", "outputScales"},
                      "unknown scaling configuration requires manual migration")
    transaction.check(value.get("owner", "content") in ("content", "compositor")
                      and value.get("mode", "physical") in ("physical", "native"), "invalid scaling owner or mode")
    for key, default, minimum, maximum in (("referenceDpi", 144, 96, 192), ("factor", 1, 0.5, 3)):
        number = value.get(key, default)
        transaction.check(type(number) in (int, float) and math.isfinite(number)
                          and minimum <= number <= maximum, f"invalid scaling {key}")
    for key, amount, maximum in (("outputs", "factor", 3), ("outputScales", "scale", 4)):
        entries = value.get(key, [])
        transaction.check(isinstance(entries, list) and len(entries) <= 32, f"invalid scaling {key}")
        names = set()
        for entry in entries:
            transaction.check(isinstance(entry, dict) and set(entry) == {"name", amount}, f"invalid scaling {key} entry")
            name, number = entry["name"], entry[amount]
            transaction.check(isinstance(name, str) and 0 < len(name) <= 128
                              and not any(ord(char) < 32 or ord(char) == 127 for char in name)
                              and name not in names, f"invalid or duplicate scaling {key} name")
            if key == "outputScales":
                transaction.check(re.fullmatch(r"[A-Za-z0-9_.:-]+", name) is not None and name not in ("-", "--"),
                                  "invalid output scale connector")
            names.add(name)
            transaction.check(type(number) in (int, float) and math.isfinite(number)
                              and 0.5 <= number <= maximum, f"invalid scaling {key} value")
    if owner == "compositor":
        transaction.check(value.get("mode", "physical") == "physical" and not value.get("outputs", []),
                          "compositor scaling requires physical mode and no legacy content overrides; migrate them explicitly")
    return {**policy, "scaling": {**value, "owner": owner}}


def generated_entries(inputs, root, username, label, preferred_output, configure_greetd, quickshell, scaling_owner=None):
    entries = []
    templates = {origin: data for origin, _, data, _ in inputs}
    policy_path = root / GENERATED["generated/login.json"]
    safe_target(root, policy_path)
    policy = None
    policy_mode = 0o644
    if not policy_path.exists():
        require_account(username, "login")
        label = label or username
        transaction.check(len(label) <= 256 and not any(ord(c) < 32 or ord(c) == 127 for c in label),
                          "invalid login label")
        policy = json.loads(templates["config/login.example.json"])
        policy["accounts"] = [{"id": "primary", "label": label, "username": username}]
        policy["defaultAccount"] = "primary"
        if preferred_output is not None:
            policy["preferredOutput"] = preferred_output
    elif scaling_owner is not None:
        data, policy_mode = transaction.read_file(policy_path)
        transaction.check(len(data) <= 65536, "login configuration is too large")
        policy = json.loads(data)
    else:
        print("preserve etc/harmony/login.json")
    if policy is not None:
        if scaling_owner is not None:
            policy = with_scaling_owner(policy, scaling_owner)
        entries.append(("generated/login.json", GENERATED["generated/login.json"],
                        (json.dumps(policy, indent=2) + "\n").encode(), policy_mode))
    if configure_greetd:
        data = templates["integrations/greetd/greetd.toml"]
        # Older staged payloads use the private runtime in the template.
        markers = [runtime.encode() for runtime in RUNTIMES if runtime.encode() in data]
        transaction.check(len(markers) == 1 and data.count(markers[0]) == 1, "invalid greetd command template")
        data = data.replace(markers[0], quickshell.encode())
        entries.append(("generated/greetd.toml", GENERATED["generated/greetd.toml"], data, 0o644))
    return entries


def preflight(root, entries):
    safe_target(root, root / BACKUPS, directory=True)
    changes = []
    seen = set()
    for origin, destination, data, mode in entries:
        transaction.check(destination_for(origin) == destination and destination not in seen,
                          "invalid or duplicate system-login destination")
        seen.add(destination)
        target = root / destination
        safe_target(root, target)
        before = transaction.fingerprint(target)
        if destination in (Path("etc/harmony/greeter.sway"), Path("etc/harmony/login-input.sway")) and before is not None:
            print(f"preserve {destination}")
            continue
        after = transaction.metadata(data, mode)
        if before != after:
            changes.append({"path": str(destination), "source": origin,
                            "before": before, "after": after, "data": data})
    return changes


def restore(root, backup, dry_run):
    transaction.check(backup.parent == root / BACKUPS, "backup is outside the system-login backup directory")
    safe_target(root, backup / "manifest.json")
    manifest = json.loads(transaction.read_file(backup / "manifest.json")[0])
    for entry in manifest["files"]:
        relative = transaction.relative(entry["path"])
        safe_target(root, root / relative)
        if entry["before"] is not None:
            safe_target(root, backup / "files" / relative)
    # Older journals can be restored out of order. Don't put gated PAM rules
    # back after another restore has removed their (previously unchanged) module.
    files = {entry["path"]: entry for entry in manifest["files"]}
    pam = GENERATED["generated/greetd.pam"]
    module = stage_login.PAM_MODULE_DESTINATION
    if str(pam) in files or str(module) in files:
        def restored_file(path):
            entry = files.get(str(path))
            if entry is not None and entry["before"] is None:
                return None
            target = (backup / "files" if entry is not None else root) / path
            safe_target(root, target)
            return target if target.is_file() else None

        policy = restored_file(pam)
        if policy and any(FIRST_LOGIN.encode() in line.partition(b"#")[0].split()
                          for line in policy.read_bytes().splitlines()):
            transaction.check(restored_file(module) is not None,
                              "restore requires the password-first PAM module; reinstall --password-first first")
    transaction.restore(root, backup, dry_run, backup_root=BACKUPS,
                        destination_for=restore_destination_for, expected_kind=KIND)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--system-login", action="store_true", help="select system-login installation")
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--check", action="store_true")
    action.add_argument("--dry-run", action="store_true")
    action.add_argument("--install", action="store_true")
    action.add_argument("--restore", type=Path, metavar="BACKUP")
    parser.add_argument("--destdir", type=Path, help="isolated system-root tree, not a home directory")
    parser.add_argument("--payload", type=Path, help="verified stage_login.py output")
    parser.add_argument("--login-user", help="initial login account, required when login.json is absent")
    parser.add_argument("--login-label", help="initial account label; defaults to its username")
    parser.add_argument("--preferred-output", choices=("external", "internal"),
                        help="initial display preference (default: external)")
    parser.add_argument("--configure-greetd", action="store_true", help="back up and write greetd config; do not activate it")
    parser.add_argument("--pam-only", action="store_true",
                        help="apply only explicit PAM options, without deploying runtime or other configuration")
    parser.add_argument("--gnome-keyring", action="store_true",
                        help="back up and add optional GNOME Keyring hooks to greetd PAM only")
    fingerprint = parser.add_mutually_exclusive_group()
    fingerprint.add_argument("--password-first", dest="fingerprint", action="store_const", const="password-first",
                             help="opt in to fingerprint after the first local password login per user each boot")
    fingerprint.add_argument("--fingerprint", dest="fingerprint", action="store_const", const="fingerprint", default=None,
                             help="enable greetd-only fingerprint first: three attempts, no idle timeout")
    fingerprint.add_argument("--no-fingerprint", dest="fingerprint", action="store_const", const=False,
                             help="use the system auth include without Harmony fingerprint (default for full installs)")
    scaling = parser.add_mutually_exclusive_group()
    scaling.add_argument("--compositor-scaling", dest="scaling_owner", action="store_const", const="compositor",
                         help="back up login JSON and move greeter physical sizing to Sway output scales")
    scaling.add_argument("--content-scaling", dest="scaling_owner", action="store_const", const="content",
                         help="back up login JSON and retain the legacy content-sizing policy")
    parser.add_argument("--quickshell", choices=RUNTIMES, default=SYSTEM_RUNTIME,
                        help=f"greeter runtime (default: {SYSTEM_RUNTIME}); never changes desktop PATH or system Quickshell")
    args = parser.parse_args()
    if not args.restore and not args.pam_only and args.fingerprint is None:
        args.fingerprint = False
    root = Path(os.path.abspath(args.destdir)) if args.destdir else Path("/")
    source = Path(__file__).resolve().parents[1]
    old_umask = os.umask(0o022)
    try:
        if args.fingerprint == "password-first":
            print("system-login: first greetd login per user per boot requires a local password; later logins offer fingerprint.")
        elif args.fingerprint:
            print("system-login: requested fingerprint first, three verification attempts, no idle timeout.")
            print("system-login: password fallback waits for PAM; no immediate password-switch action is provided.")
        elif args.fingerprint is False:
            print("system-login: use the system auth include without Harmony fingerprint; locker PAM is unchanged.")
        transaction.check(sys.version_info >= (3, 11), "Python 3.11 or later is required")
        transaction.check(not args.destdir or root != Path("/"), "--destdir must be an isolated system root")
        transaction.check(not (args.destdir and args.check), "--check inspects live host dependencies and cannot be combined with --destdir")
        transaction.check(not (args.restore and args.fingerprint is not None),
                          "fingerprint options cannot be combined with --restore")
        transaction.check(not (args.restore and args.scaling_owner is not None),
                          "scaling options cannot be combined with --restore")
        transaction.check(not args.pam_only or (
            (args.fingerprint is not None or args.gnome_keyring)
            and not (args.restore or args.payload or args.configure_greetd or args.scaling_owner or args.login_user
                     or args.login_label or args.preferred_output)),
            "--pam-only requires a PAM option and cannot change other configuration or restore a backup")
        if args.destdir:
            transaction.check(os.geteuid() != 0, "run isolated system-login operations as an unprivileged user")
            transaction.safe_path(root, directory=True)
            transaction.check(root.is_dir(), "create the isolated system-root directory before installing")
            stage_login.trusted_parent(root)
        transaction.check(args.destdir is not None or not (args.install or args.restore) or os.geteuid() == 0,
                          "live system-login install/restore requires root")
        pam_source = stage_login.read_pam_source(source) if args.fingerprint == "password-first" else None
        if args.check:
            host_dependencies(args.quickshell)
            if args.gnome_keyring or args.fingerprint is not None:
                pam_entries(root, args.fingerprint, args.gnome_keyring)
            if pam_source is not None:
                stage_login.pam_module_entry(pam_source)
            if args.scaling_owner is not None:
                with_scaling_owner(json.loads(transaction.read_file(root / GENERATED["generated/login.json"])[0]), args.scaling_owner)
            return 0
        if args.restore:
            restore(root, Path(os.path.abspath(args.restore)), False)
            return 0
        if not args.destdir and args.install:
            host_dependencies(args.quickshell)
        payload = Path(os.path.abspath(args.payload)) if args.payload else None
        entries = []
        if not args.pam_only:
            entries = load_entries(source, payload, pam_source=pam_source)
            entries.extend(generated_entries(entries, root, args.login_user, args.login_label,
                                             args.preferred_output, args.configure_greetd, args.quickshell, args.scaling_owner))
        if pam_source is not None:
            # Install the module before activating any PAM rules that reference it.
            entries.append(stage_login.pam_module_entry(pam_source))
        if args.gnome_keyring or args.fingerprint is not None:
            entries.extend(pam_entries(root, args.fingerprint, args.gnome_keyring))
        changes = preflight(root, entries)
        for entry in changes:
            print(f"{'replace + back up' if entry['before'] else 'create'} {entry['path']}")
        print(f"{len(changes)} system-login file(s) would change. No packages, users, services or boot configuration are activated.")
        if args.install:
            transaction.install(root, changes, {"kind": KIND, **stage.provenance(source)},
                                backup_root=BACKUPS, destination_for=destination_for, expected_kind=KIND)
    except (transaction.InstallError, stage_login.StageError, OSError, RuntimeError, ValueError, KeyError, TypeError) as error:
        print(f"install-login: {error}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        print("install-login: interrupted", file=sys.stderr)
        return 130
    finally:
        os.umask(old_umask)
    return 0


if __name__ == "__main__":
    sys.exit(main())
