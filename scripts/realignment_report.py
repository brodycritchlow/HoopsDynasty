#!/usr/bin/env python3
"""Conference realignment report for a Campus Dynasty save.

Copies the saves off the iPhone (read-only: nothing is written back) or uses a local Documents
directory, then runs app/test_tools/realignment_report_test.dart on the chosen slot: every move so far,
what's pending, when the next wave can come, and where your school stands against the rules.

  scripts/realignment_report.py                 # slot 2, from the connected iPhone
  scripts/realignment_report.py --slot 1
  scripts/realignment_report.py --backup app/build/iphone-backups/<run>/Documents
"""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import install_iphone as iphone

APP = iphone.APP
BUNDLE_ID = 'com.thorn.campusDynasty'
PROBE = 'test_tools/realignment_report_test.dart'
MARKER = '│ '


def report_lines(output):
    """The report's own lines from `flutter test` output (the probe prefixes them with MARKER)."""
    return [line[len(MARKER):] for line in output.splitlines() if line.startswith(MARKER)]


def ensure_flutter():
    if shutil.which('flutter') is None:
        nix = Path.home() / '.nix-profile' / 'bin'
        if (nix / 'flutter').exists():
            os.environ['PATH'] = f"{nix}{os.pathsep}{os.environ['PATH']}"
    if shutil.which('flutter') is None:
        raise RuntimeError('flutter is missing from PATH.')


def copy_from_phone(device, destination):
    print('Copying saves from the iPhone (read-only)...', flush=True)
    iphone.device_command(device, 'copy', 'from', '--source', 'Documents',
                          '--destination', str(destination), '--domain-type', 'appDataContainer',
                          '--domain-identifier', BUNDLE_ID)
    if not (destination / 'saves').is_dir():
        raise RuntimeError('No saves folder came off the iPhone.')


def run_report(documents, slot):
    result = subprocess.run(
        ['flutter', 'test', PROBE, f'--dart-define=SAVE_BACKUP={documents}', f'--dart-define=SAVE_SLOT={slot}'],
        cwd=APP, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )
    lines = report_lines(result.stdout)
    if result.returncode != 0 or not lines:
        print(result.stdout, file=sys.stderr)
        raise RuntimeError(f'The report probe failed (exit {result.returncode}).')
    return lines


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--slot', type=int, default=2, help='save slot (default 2)')
    parser.add_argument('--backup', metavar='DOCUMENTS', type=Path,
                        help='use this local Documents directory instead of the iPhone')
    parser.add_argument('--device', metavar='DEVICE_ID', help='select a device when several are connected')
    args = parser.parse_args()
    ensure_flutter()

    with tempfile.TemporaryDirectory(prefix='campus-dynasty-report-') as temp:
        if args.backup:
            documents = args.backup.resolve()
        else:
            if sys.platform != 'darwin' or shutil.which('xcrun') is None:
                raise RuntimeError('Copying from the iPhone needs macOS and Xcode; pass --backup instead.')
            documents = Path(temp) / 'Documents'
            copy_from_phone(iphone.select_device(args.device), documents)
        if not (documents / 'saves' / f'{args.slot}.save.gz').is_file():
            raise RuntimeError(f'No save in slot {args.slot} under {documents / "saves"}.')
        print(f'Running the report on slot {args.slot}...\n', flush=True)
        print('\n'.join(run_report(documents, args.slot)))


if __name__ == '__main__':
    try:
        main()
    except subprocess.CalledProcessError as error:
        if error.stdout:
            print(error.stdout, file=sys.stderr)
        print(f'Command failed (exit {error.returncode}).', file=sys.stderr)
        sys.exit(1)
    except (RuntimeError, OSError, ValueError, KeyError) as error:
        print(f'Error: {error}', file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        print('\nCancelled.', file=sys.stderr)
        sys.exit(130)
