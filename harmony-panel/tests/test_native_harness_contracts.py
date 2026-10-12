"""Offline checks for native-fixture readiness, without starting native hosts."""

import subprocess
import unittest

from test_bar_visibility_native import ipc_returns


class NativeHarnessContractsTests(unittest.TestCase):
    def test_socket_error_with_zero_exit_is_not_a_ready_response(self):
        result = subprocess.CompletedProcess([], 0, stdout="ERROR quickshell.ipc: Socket Error QLocalSocket::PeerClosedError\n", stderr="")
        self.assertFalse(ipc_returns(result, "true"))

    def test_only_successful_expected_value_is_ready(self):
        for returncode, output, ready in [(0, "true\n", True), (0, "false\n", False), (1, "true\n", False), (0, "", False)]:
            with self.subTest(returncode=returncode, output=output):
                result = subprocess.CompletedProcess([], returncode, stdout=output, stderr="")
                self.assertEqual(ipc_returns(result, "true"), ready)


if __name__ == "__main__":
    unittest.main()
