"""Checks for realignment_report.py; these never run Flutter or contact a device.

Run with: python3 -m unittest discover -s scripts -p 'test_realignment_report.py'
"""

from contextlib import redirect_stderr
import io
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import realignment_report as report


class ReportLinesTest(unittest.TestCase):
    def test_keeps_only_the_probe_lines(self):
        output = '\n'.join([
            '00:00 +0: loading test_tools/realignment_report_test.dart',
            '│ UC Davis · Big East · season 57 (2075) · Week 1',
            '│ ',
            '│   ↑ UC Davis (you): Mountain West → Big East',
            '00:01 +1: All tests passed!',
        ])
        self.assertEqual(report.report_lines(output),
                         ['UC Davis · Big East · season 57 (2075) · Week 1', '',
                          '  ↑ UC Davis (you): Mountain West → Big East'])

    def test_failed_probe_raises_with_its_output(self):
        failed = subprocess.CompletedProcess([], 1, stdout='Compilation failed')
        with patch.object(report.subprocess, 'run', return_value=failed), redirect_stderr(io.StringIO()) as err:
            with self.assertRaises(RuntimeError):
                report.run_report(Path('/nowhere'), 2)
        self.assertIn('Compilation failed', err.getvalue())

    def test_missing_slot_is_an_error_before_flutter_runs(self):
        with tempfile.TemporaryDirectory() as temp:
            (Path(temp) / 'saves').mkdir()
            argv = ['realignment_report.py', '--backup', temp, '--slot', '3']
            with patch.object(sys, 'argv', argv), patch.object(report, 'ensure_flutter'), \
                    patch.object(report, 'run_report') as run:
                with self.assertRaisesRegex(RuntimeError, 'No save in slot 3'):
                    report.main()
                run.assert_not_called()


if __name__ == '__main__':
    unittest.main()
