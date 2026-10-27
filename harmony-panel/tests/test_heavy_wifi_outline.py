"""Check the authored inset against every side of the production contours."""

import json
import math
from pathlib import Path
import re
import unittest


ARTWORK = Path(__file__).resolve().parents[1] / "assets/icons/HeavyArtwork.js"


def flatten(path):
    tokens = re.findall(r"[A-Za-z]|[-+]?(?:\d*\.\d+|\d+)(?:[eE][-+]?\d+)?", path)
    points = []
    current = start = (0, 0)
    i = 0
    while i < len(tokens):
        command = tokens[i]
        i += 1
        if command == "Z":
            points.append(start)
            current = start
            continue
        count = {"M": 2, "L": 2, "H": 1, "V": 1, "C": 6, "Q": 4, "A": 7}[command]
        args = list(map(float, tokens[i:i + count]))
        i += count
        if command == "M":
            current = start = tuple(args)
            points.append(current)
            continue
        if command in ("L", "H", "V"):
            current = tuple(args) if command == "L" else (args[0], current[1]) if command == "H" else (current[0], args[0])
            points.append(current)
            continue
        end = tuple(args[-2:])
        if command == "A":
            # SVG endpoint-to-centre conversion, including rotation/radius correction.
            rx, ry, rotation, large, sweep, _, _ = args
            rx, ry = abs(rx), abs(ry)
            phi = math.radians(rotation)
            co, si = math.cos(phi), math.sin(phi)
            dx, dy = (current[0] - end[0]) / 2, (current[1] - end[1]) / 2
            xp, yp = co * dx + si * dy, -si * dx + co * dy
            correction = max(1, math.sqrt((xp / rx) ** 2 + (yp / ry) ** 2))
            rx, ry = rx * correction, ry * correction
            numerator = max(0, rx * rx * ry * ry - rx * rx * yp * yp - ry * ry * xp * xp)
            factor = (-1 if bool(large) == bool(sweep) else 1) * math.sqrt(numerator / (rx * rx * yp * yp + ry * ry * xp * xp))
            cxp, cyp = factor * rx * yp / ry, -factor * ry * xp / rx
            cx = co * cxp - si * cyp + (current[0] + end[0]) / 2
            cy = si * cxp + co * cyp + (current[1] + end[1]) / 2
            angle = math.atan2((yp - cyp) / ry, (xp - cxp) / rx)
            finish = math.atan2((-yp - cyp) / ry, (-xp - cxp) / rx)
            delta = (finish - angle) % (2 * math.pi)
            if not sweep:
                delta -= 2 * math.pi
            for step in range(1, 65):
                a = angle + delta * step / 64
                points.append((cx + co * rx * math.cos(a) - si * ry * math.sin(a), cy + si * rx * math.cos(a) + co * ry * math.sin(a)))
        else:
            controls = [current] + list(zip(args[::2], args[1::2]))
            for step in range(1, 65):
                t = step / 64
                work = controls[:]
                while len(work) > 1:
                    work = [((1 - t) * a[0] + t * b[0], (1 - t) * a[1] + t * b[1]) for a, b in zip(work, work[1:])]
                points.append(work[0])
        current = end
    return points


def distance(point, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = max(0, min(1, ((point[0] - a[0]) * dx + (point[1] - a[1]) * dy) / (dx * dx + dy * dy))) if dx or dy else 0
    return math.hypot(point[0] - a[0] - t * dx, point[1] - a[1] - t * dy)


def inside(point, polygon):
    x, y = point
    crossings = 0
    for a, b in zip(polygon, polygon[1:]):
        if (a[1] > y) != (b[1] > y) and x < a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1]):
            crossings += 1
    return crossings % 2 == 1


class HeavyWifiOutlineTests(unittest.TestCase):
    def test_all_outline_samples_are_inside_and_point_375_from_contour(self):
        source = ARTWORK.read_text()
        arrays = [json.loads(re.search(r"const " + name + r" = (\[.*?\]);", source).group(1)) for name in ("wifi", "wifiOutline")]
        self.assertEqual([len(array) for array in arrays], [3, 3])
        for band, (contour, outline) in enumerate(zip(*arrays)):
            polygon = flatten(contour)
            samples = flatten(outline)
            # Include line interiors as well as every flattened curve sample.
            samples += [(a[0] + (b[0] - a[0]) * step / 64, a[1] + (b[1] - a[1]) * step / 64) for a, b in zip(samples, samples[1:]) for step in range(1, 64)]
            for point in samples:
                with self.subTest(band=band, point=point):
                    self.assertTrue(inside(point, polygon))
                    nearest = min(distance(point, a, b) for a, b in zip(polygon, polygon[1:]))
                    self.assertGreaterEqual(nearest, 0.365)
                    self.assertLessEqual(nearest, 0.385)

    def test_flatten_handles_quadratic_cubic_rotated_arc_and_lines(self):
        for path in ("M 0,0 Q 1,2 2,0 L 0,0 Z", "M 0,0 C 0,2 2,2 2,0 H 0 V 0 Z", "M 0,0 A 2,1 30 0 1 3,1 L 0,0 Z"):
            points = flatten(path)
            self.assertGreaterEqual(len(points), 67)
            self.assertEqual(points[0], points[-1])
            self.assertTrue(all(math.isfinite(v) for point in points for v in point))
