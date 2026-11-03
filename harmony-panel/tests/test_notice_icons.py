"""The notification copies exactly the approved full-signal contours."""

import json
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET


PANEL = Path(__file__).resolve().parent.parent


class NoticeIconsTests(unittest.TestCase):
    def test_notice_paths_equal_current_full_signal_glyphs(self):
        ripple = re.findall(r'path: root.waves >= [123] \? "([^"]+)"',
                            (PANEL / "NetworkIcon.qml").read_text())
        heavy = json.loads(re.search(r"const wifi = (\[.*\]);",
                                    (PANEL / "assets/icons/HeavyArtwork.js").read_text())[1])
        for name, paths, box in [("notice-wifi.svg", ripple, "0 0 20 18"),
                                 ("notice-wifi-heavy.svg", heavy, "0 0 22 22")]:
            with self.subTest(name=name):
                self.assertEqual(len(paths), 3)
                root = ET.parse(PANEL / "assets/icons" / name).getroot()
                self.assertEqual(root.attrib, {"viewBox": box, "fill": "#e0e0e0"})
                self.assertEqual([p.attrib for p in root], [{"d": path} for path in paths])
                self.assertTrue(all(p.tag == "{http://www.w3.org/2000/svg}path" for p in root))


if __name__ == "__main__":
    unittest.main()
