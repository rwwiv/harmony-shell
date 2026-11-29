"""Fresh Qt theme resolution, bounded by the resident launcher's worker deadline."""

import base64
import json
import os
import sys

from launcher_cli import icon_search_paths, read_loose_icons

MAX_REQUEST = 1024 * 1024
MAX_RESPONSE = 32 * 1024 * 1024


def read_names(stream):
    request = stream.readline(MAX_REQUEST + 1)
    if len(request) > MAX_REQUEST:
        raise ValueError("icon refresh request exceeds 1 Mi characters")
    names = json.loads(request)
    if (not isinstance(names, list) or len(names) > 4096
            or any(not isinstance(name, str) or len(name) > 4096 or "\0" in name for name in names)):
        raise ValueError("invalid icon refresh names")
    return sorted(set(names))


def refresh_icons():
    names = read_names(sys.stdin)
    try:
        from PySide6.QtCore import QBuffer, QIODevice
        from PySide6.QtGui import QGuiApplication, QIcon
    except ImportError as error:
        raise ValueError("icon refresh requires PySide6") from error

    # Use the same platform theme and QS_ICON_THEME as Quickshell, but never
    # create a window. Its offscreen test platform supplies no filesystem paths.
    if os.environ.get("QS_ICON_THEME"):
        QIcon.setThemeName(os.environ["QS_ICON_THEME"])
    app = QGuiApplication(["harmony-icon-refresh"])
    paths = icon_search_paths()
    if not any(path.startswith("/") for path in QIcon.themeSearchPaths()):
        QIcon.setThemeSearchPaths([str(path) for path in paths if path.name != "pixmaps"] + QIcon.themeSearchPaths())
    # Quickshell adds XDG pixmaps directories to the platform's fallback paths.
    fallbacks = QIcon.fallbackSearchPaths()
    for path in paths:
        if path.name == "pixmaps" and str(path) not in fallbacks:
            fallbacks.append(str(path))
    QIcon.setFallbackSearchPaths(fallbacks)
    themed = {}
    size = 0
    for name in names:
        themed[name] = ""
        if not name or name.startswith(("/", "file://")):
            continue
        icon = QIcon.fromTheme(name)
        if icon.isNull():
            continue
        pixmap = icon.pixmap(128, 128)
        if pixmap.isNull():
            raise ValueError(f"cannot render themed icon: {name}")
        buffer = QBuffer()
        if not buffer.open(QIODevice.OpenModeFlag.WriteOnly) or not pixmap.save(buffer, "PNG"):
            raise ValueError(f"cannot encode themed icon: {name}")
        # Returning image://icon/name would re-enter the resident's stale Qt
        # cache. PNG data URLs carry the freshly resolved pixels themselves.
        themed[name] = "data:image/png;base64," + base64.b64encode(bytes(buffer.data())).decode("ascii")
        buffer.close()
        size += len(themed[name])
        if size > MAX_RESPONSE:
            raise ValueError("icon refresh response exceeds 32 Mi characters")
    response = json.dumps({"themed": themed, "loose": read_loose_icons(strict=True)}, sort_keys=True, separators=(",", ":"))
    if len(response) > MAX_RESPONSE:
        raise ValueError("icon refresh response exceeds 32 Mi characters")
    print(response, flush=True)
    app.quit()
    return 0
