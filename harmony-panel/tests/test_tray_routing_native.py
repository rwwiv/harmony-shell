"""Production tray route, host and strip on private offscreen platform doubles."""

import unittest

import test_popup_animation as animation


class TrayRoutingNativeTests(unittest.TestCase):
    def test_routing_admission_focus_toggling_and_surface_exclusion(self):
        animation.PopupAnimationTests.run_fixture(
            self, "TrayRoutingFixture.qml", "TRAY_ROUTING_RESULTS 10 0 0"
        )


if __name__ == "__main__":
    unittest.main()
