"""Render synthetic menu alpha variants, never connect to a desktop or services."""

import argparse
import io
import json
import os
from pathlib import Path
import sys

os.environ.pop("WAYLAND_DISPLAY", None)
os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_SCALE_FACTOR"] = "1"
os.environ["QT_QUICK_BACKEND"] = "rhi"
os.environ["QSG_RHI_BACKEND"] = "opengl"

from PIL import Image, ImageDraw
from PySide6.QtCore import QBuffer, QIODevice, QTimer, QUrl
from PySide6.QtGui import QColor, QGuiApplication
from PySide6.QtQuick import QQuickView

FIXTURES = {
    "audio": "AudioPanelPreview.qml",
    "bluetooth": "BluetoothPanelPreview.qml",
    "battery": "BatteryPanelPreview.qml",
    "tailscale": "VpnPanelPreview.qml",
    "network": "NetworkSectionsPreview.qml",
    "controls": "ControlsPanelPreview.qml",
}
ALPHAS = (0.96, 0.90, 0.85, 1.0)
BACKGROUNDS = ("dark", "light", "pattern")


def backdrop(size, name):
    image = Image.new("RGBA", size, "#101010" if name == "dark" else "#f0f0f0")
    if name == "pattern":
        draw = ImageDraw.Draw(image)
        colors = ("#f0f0f0", "#101010", "#c46742", "#427fc4")
        for y in range(0, size[1], 32):
            for x in range(0, size[0], 32):
                draw.rectangle(
                    (x, y, x + 31, y + 31), fill=colors[(x // 32 + y // 32) % 4]
                )
    return image


def luminance(rgb):
    linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]
    return sum(c * w for c, w in zip(linear, (0.2126, 0.7152, 0.0722)))


def contrast(text, background):
    values = sorted((luminance(text), luminance(background)))
    return (values[1] + 0.05) / (values[0] + 0.05)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    target = args.output.expanduser()
    if target.exists():
        parser.error("Refusing to overwrite existing study")
    target.mkdir(parents=True)
    # Read appearance fields only. Never pass unrelated settings to previews.
    settings = Path.home() / ".config/harmony-panel/settings.json"
    raw = (
        json.loads(settings.read_text()).get("appearance", {})
        if settings.exists()
        else {}
    )
    appearance = {
        key: raw[key] for key in ("popup", "roundedCorners", "heavy") if key in raw
    }
    app = QGuiApplication([sys.argv[0]])
    app.setQuitOnLastWindowClosed(False)
    pending = [(panel, alpha) for panel in FIXTURES for alpha in ALPHAS]
    pictures = {}
    roles = {}
    views = []
    failure = []

    def next_preview():
        if not pending:
            app.quit()
            return
        panel, alpha = pending.pop(0)
        variant = json.loads(json.dumps(appearance))
        variant.setdefault("popup", {}).setdefault("surface", {})["opacity"] = alpha
        view = QQuickView()
        views.append(view)
        view.setColor(QColor("transparent"))
        view.setInitialProperties(
            {
                "settingsJson": json.dumps({"appearance": variant}),
                "previewSource": QUrl.fromLocalFile(
                    str(Path(__file__).with_name(FIXTURES[panel]))
                ),
            }
        )
        view.setSource(
            QUrl.fromLocalFile(str(Path(__file__).with_name("OpacityAuditPreview.qml")))
        )
        if view.status() == QQuickView.Error:
            failure.extend(error.toString() for error in view.errors())
            app.exit(1)
            return
        view.show()

        def render():
            try:
                image = view.grabWindow()
                if image.isNull():
                    raise RuntimeError("Empty offscreen image")
                buffer = QBuffer()
                buffer.open(QIODevice.WriteOnly)
                if not image.save(buffer, "PNG"):
                    raise RuntimeError("PNG encoding failed")
                pictures[panel, alpha] = (
                    Image.open(io.BytesIO(bytes(buffer.data())))
                    .convert("RGBA")
                    .crop((0, 0, 376, image.height()))
                )
                root = view.rootObject()
                for role in ("surface", "primary", "secondary"):
                    color = root.property(role + "Color")
                    roles[role] = color.getRgbF()[:3]
                view.close()
                view.deleteLater()
                views.remove(view)
            except Exception as error:
                failure.append(str(error))
                app.exit(1)
            else:
                QTimer.singleShot(0, next_preview)

        QTimer.singleShot(350, render)

    QTimer.singleShot(0, next_preview)
    result = app.exec()
    if result or failure:
        raise SystemExit("Offline preview failed: " + "; ".join(failure))
    for panel in FIXTURES:
        height = pictures[panel, ALPHAS[0]].height
        sheet = Image.new(
            "RGB", (376 * len(ALPHAS), (height + 32) * len(BACKGROUNDS)), "#222222"
        )
        draw = ImageDraw.Draw(sheet)
        for row, background in enumerate(BACKGROUNDS):
            for column, alpha in enumerate(ALPHAS):
                preview = pictures[panel, alpha]
                tile = Image.alpha_composite(
                    backdrop(preview.size, background), preview
                )
                x, y = column * 376, row * (height + 32)
                draw.text(
                    (x + 12, y + 8),
                    f"{panel} | {alpha:.0%} surface | {background}",
                    fill="white",
                )
                sheet.paste(tile.convert("RGB"), (x, y + 32))
        sheet.save(target / f"{panel}-opacity.png")
    evidence = {
        "configured_surface_opacity": appearance.get("popup", {})
        .get("surface", {})
        .get("opacity", 0.96),
        "resolved_rgb": {
            role: [round(c * 255) for c in rgb] for role, rgb in roles.items()
        },
        "white_backdrop_contrast": {},
    }
    for alpha in (0.60,) + ALPHAS:
        composite = tuple(c * alpha + 1 - alpha for c in roles["surface"])
        evidence["white_backdrop_contrast"][str(alpha)] = {
            role: round(contrast(roles[role], composite), 2)
            for role in ("primary", "secondary")
        }
    (target / "contrast.json").write_text(json.dumps(evidence, indent=2) + "\n")
    print(target)


if __name__ == "__main__":
    main()
