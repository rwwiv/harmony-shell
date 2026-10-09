"""Render and verify production bar/OSD pixels without compositor or services."""

import sys
from pathlib import Path

from test_osd_surface import OsdSurfaceTests

if __name__ == "__main__":
    destination = Path(sys.argv[1]).resolve()
    if destination.exists():
        raise SystemExit(f"Refusing to overwrite {destination}")
    OsdSurfaceTests().render_surface(True, destination)
    print(destination)
