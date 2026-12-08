"""Deployment safety checks; these never build or contact a real device.

Run with: python3 -m unittest discover -s scripts -p 'test_install_iphone.py'
"""

from contextlib import redirect_stderr, redirect_stdout
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import install_iphone as installer


class DeviceCommandTest(unittest.TestCase):
    def test_launch_bundle_id_follows_all_device_options(self):
        def run(command):
            self.assertEqual(command[:5], ['xcrun', 'devicectl', 'device', 'process', 'launch'])
            self.assertEqual(command[5:10], ['--device', 'discovered-device', '--timeout', '30',
                                           '--json-output'])
            self.assertEqual(command[11:], ['example.app'])
            Path(command[10]).write_text(json.dumps({'result': {'launched': True}}))

        with patch.object(installer, 'run', side_effect=run):
            self.assertEqual(installer.device_command('discovered-device', 'process', 'launch',
                                                     'example.app'), {'launched': True})


class InstallIphoneTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.app = Path(directory.name)
        self.calls = []
        self.fail_backup = False
        self.fail_launch = False
        self.missing_save = False
        self.backup = None
        self.saves = ['2.meta.json', '2.save.gz']
        for context in (
            patch.object(installer, 'APP', self.app),
            patch.object(installer, 'device_command', side_effect=self.device_command),
            redirect_stdout(io.StringIO()),
            redirect_stderr(io.StringIO()),
        ):
            context.__enter__()
            self.addCleanup(context.__exit__, None, None, None)

    def device_command(self, device, *arguments):
        self.calls.append(arguments[:2])
        if arguments[:2] == ('info', 'apps'):
            return {'apps': [{'bundleIdentifier': 'example.app'}]}
        if arguments[:2] == ('copy', 'from'):
            if self.fail_backup:
                raise subprocess.CalledProcessError(1, ['devicectl', 'copy'])
            self.backup = Path(arguments[arguments.index('--destination') + 1])
            (self.backup / 'saves').mkdir(parents=True)
            for name in self.saves:
                (self.backup / 'saves' / name).write_bytes(b'saved data')
        if arguments[:2] == ('info', 'files'):
            return {'files': [{'name': name} for name in self.saves
                              if not (self.missing_save and name.endswith('.save.gz'))]}
        if arguments[:2] == ('process', 'launch') and self.fail_launch:
            raise subprocess.CalledProcessError(1, ['devicectl', 'launch'])
        return {}

    def deploy(self):
        installer.deploy('discovered-device', self.app / 'Runner.app', 'example.app')

    def test_backup_failure_prevents_installation(self):
        self.fail_backup = True
        with self.assertRaises(subprocess.CalledProcessError):
            self.deploy()
        self.assertNotIn(('install', 'app'), self.calls)

    def test_update_retains_backup_and_checks_saves_before_launch(self):
        self.deploy()
        self.assertLess(self.calls.index(('copy', 'from')), self.calls.index(('install', 'app')))
        self.assertLess(self.calls.index(('info', 'files')), self.calls.index(('process', 'launch')))
        self.assertEqual((self.backup / 'saves' / '2.save.gz').read_bytes(), b'saved data')

    def test_missing_save_stops_before_launch_and_retains_backup(self):
        self.missing_save = True
        with self.assertRaisesRegex(RuntimeError, 'Save files missing'):
            self.deploy()
        self.assertNotIn(('process', 'launch'), self.calls)
        self.assertTrue((self.backup / 'saves' / '2.save.gz').is_file())

    def test_launch_failure_does_not_repeat_installation(self):
        self.fail_launch = True
        with self.assertRaises(subprocess.CalledProcessError):
            self.deploy()
        self.assertEqual(self.calls.count(('install', 'app')), 1)
        self.assertTrue(self.backup.is_dir())

    def test_first_install_needs_no_existing_documents(self):
        with patch.object(installer, 'installed', side_effect=[False, True]):
            self.deploy()
        self.assertEqual(self.calls, [('install', 'app'), ('process', 'launch')])

    def test_multiple_devices_require_selection_and_ignore_simulators(self):
        devices = [{'id': 'phone-a', 'name': 'A', 'targetPlatform': 'ios', 'emulator': False},
                   {'id': 'phone-b', 'name': 'B', 'targetPlatform': 'ios', 'emulator': False},
                   {'id': 'simulator', 'name': 'Simulator', 'targetPlatform': 'ios', 'emulator': True}]
        with patch.object(installer, 'run', return_value=json.dumps(devices)):
            with self.assertRaisesRegex(RuntimeError, '--device'):
                installer.select_device(None)
            self.assertEqual(installer.select_device('phone-b'), 'phone-b')
            with self.assertRaises(RuntimeError):
                installer.select_device('simulator')


if __name__ == '__main__':
    unittest.main()
