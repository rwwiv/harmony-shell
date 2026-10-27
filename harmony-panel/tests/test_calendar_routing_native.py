"""Production Calendar route and clock hosts on private offscreen doubles."""

import unittest

import test_popup_animation as animation


class CalendarRoutingNativeTests(unittest.TestCase):
    def test_routing_admission_focus_toggling_and_surface_exclusion(self):
        animation.PopupAnimationTests.run_fixture(
            self, "CalendarRoutingFixture.qml", "CALENDAR_ROUTING_RESULTS 11 0 0"
        )


if __name__ == "__main__":
    unittest.main()
