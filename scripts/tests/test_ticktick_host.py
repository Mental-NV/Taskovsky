"""Synthetic checks for the read-only Mac reference inventory."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import check_parity
import check_ticktick_host as host


class HostInventoryTests(unittest.TestCase):
    def test_component_inventory_and_pin(self):
        self.assertEqual(host.BUILD, check_parity.TICKTICK)
        rows = [(name, *values) for name, values in host.COMPONENTS.items()]
        host.check_components(rows)
        self.assertEqual(sum(row[2] for row in rows), 6)
        self.assertEqual(sum(row[3] for row in rows), 4)
        for changed in (rows[:-1], rows + rows[:1], rows + [("other", host.BUILD, False, False)],
                        [(host.IDENTIFIER, "old", True, True)] + rows[1:],
                        [(host.IDENTIFIER, host.BUILD, True, False)] + rows[1:]):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                host.check_components(changed)

    def test_only_a_separate_standard_console_login_can_proceed_to_manual_checks(self):
        host.check_login(501, 502, 502, 502, False)
        for args in ((501, 501, 501, 501, False), (501, 502, 502, 501, False),
                     (501, 502, 0, 502, False), (501, 502, 502, 502, True),
                     (501, 0, 0, 0, False), (0, 502, 502, 502, False)):
            with self.subTest(args=args), self.assertRaises(ValueError):
                host.check_login(*args)

    def test_even_zero_routes_does_not_certify_isolation(self):
        output = StringIO()
        with patch.object(sys, "argv", ["inventory", "--primary-uid", "501"]), \
             patch.object(host, "APP"), patch.object(host, "describe", return_value=("test", "", False, False)), \
             patch.object(host, "check_components"), patch.object(host, "check_login"), \
             patch.object(host.pwd, "getpwuid"), patch.object(host.os, "stat"), \
             patch.object(host, "run", return_value=b"Destination  Gateway\n"), redirect_stdout(output):
            self.assertEqual(host.main(), 0)
        self.assertIn("inet6 default routes: 0", output.getvalue())
        self.assertIn("Inventory only", output.getvalue())


if __name__ == "__main__":
    unittest.main()
