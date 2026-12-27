"""Private launcher entrypoint for service lifecycle and provider actions."""

import sys

sys.dont_write_bytecode = True

from launcher_cli import install_signal_handlers, launcher_main

if __name__ == "__main__":
    install_signal_handlers()
    sys.exit(launcher_main())
