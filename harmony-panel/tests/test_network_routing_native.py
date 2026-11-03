"""Production Network route and bar hosts on private offscreen doubles."""

import unittest

import test_popup_animation as animation


class NetworkRoutingNativeTests(unittest.TestCase):
    def test_routing_admission_focus_toggling_and_surface_exclusion(self):
        animation.PopupAnimationTests.run_fixture(
            self, "NetworkRoutingFixture.qml", "NETWORK_ROUTING_RESULTS 12 0 0"
        )


if __name__ == "__main__":
    unittest.main()
