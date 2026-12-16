"""Read ThinkPad backlight mode separately from its manual brightness."""

import errno


THINKPAD_LED = "tpacpi::kbd_backlight"


def auto_trigger_active(led):
    try:
        return "[tpacpi-kbd-auto]" in (led / "trigger").read_text().split()
    except FileNotFoundError:
        return False


def read_thinkpad(led):
    maximum = int((led / "max_brightness").read_text())
    if auto_trigger_active(led):
        return None, maximum

    try:
        current = int((led / "brightness").read_text())
    except OSError as error:
        # The firmware can enter Auto between reading the trigger and the level.
        if error.errno != errno.ENODATA:
            raise
        if auto_trigger_active(led):
            return None, maximum
        current = int((led / "brightness").read_text())
    # Older thinkpad_acpi kernels expose the EC's mode as an out-of-range level.
    return (None if current == 3 and maximum == 2 else current), maximum
