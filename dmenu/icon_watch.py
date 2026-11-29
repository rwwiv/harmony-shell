"""Watch icon cache metadata and direct roots, without walking theme trees."""

import sys
from launcher_cli import icon_search_paths


def root_metadata(root):
    paths = {root}
    try:
        for child in root.iterdir():
            if child.is_dir():
                paths.update((child, child / "index.theme", child / "icon-theme.cache"))
            elif child.suffix in (".svg", ".png", ".xpm"):
                paths.add(child)
    except FileNotFoundError:
        pass
    stamps = {}
    watches = set()
    for path in sorted(paths):
        try:
            info = path.stat()
            stamps[str(path)] = (info.st_dev, info.st_ino, info.st_mtime_ns, info.st_ctime_ns, info.st_size)
            watches.add(str(path))
        except FileNotFoundError:
            stamps[str(path)] = None
        # Missing Flatpak exports may have several missing ancestors. Watch the
        # nearest existing parent, then move down as installation creates them.
        parent = path.parent
        while not parent.exists() and parent != parent.parent:
            parent = parent.parent
        watches.add(str(parent))
    return stamps, watches


def metadata(roots, states):
    stamps = {}
    watches = set()
    for root in roots:
        try:
            states[root] = root_metadata(root)
        except OSError as error:
            print(f"icon watcher: metadata check failed for {root}; retaining previous root state: {error}", file=sys.stderr, flush=True)
        root_stamps, root_watches = states.get(root, ({}, set()))
        stamps.update(root_stamps)
        watches.update(root_watches)
    return stamps, watches


def watch_icons(*, interval_ms=60000):
    try:
        from PySide6.QtCore import QCoreApplication, QFileSystemWatcher, QTimer
    except ImportError as error:
        raise ValueError("icon watching requires PySide6") from error

    app = QCoreApplication(["harmony-icon-watch"])
    watcher = QFileSystemWatcher()
    debounce = QTimer()
    debounce.setSingleShot(True)
    debounce.setInterval(250)
    reconcile_timer = QTimer()
    reconcile_timer.setInterval(interval_ms)
    previous = None
    states = {}
    roots = icon_search_paths()

    def reconcile():
        nonlocal previous
        try:
            stamps, desired = metadata(roots, states)
            current = set(watcher.files()) | set(watcher.directories())
            removed = current - desired
            if removed:
                failed = watcher.removePaths(sorted(removed))
                if failed:
                    print(f"icon watcher: could not remove watches: {failed}", file=sys.stderr, flush=True)
            added = desired - current
            if added:
                failed = watcher.addPaths(sorted(added))
                if failed:
                    print(f"icon watcher: could not add watches; retrying on metadata check: {failed}", file=sys.stderr, flush=True)
            if stamps != previous:
                previous = stamps
                print("changed", flush=True)
        except OSError as error:
            print(f"icon watcher: metadata check failed; retaining previous state: {error}", file=sys.stderr, flush=True)

    watcher.fileChanged.connect(lambda _path: debounce.start())
    watcher.directoryChanged.connect(lambda _path: debounce.start())
    debounce.timeout.connect(reconcile)
    reconcile_timer.timeout.connect(reconcile)
    reconcile()
    reconcile_timer.start()
    return app.exec()
