#!/usr/bin/env python3
"""Build, back up saves, install, and launch Campus Dynasty on a physical iPhone."""

import argparse
from datetime import datetime
import json
from pathlib import Path
import plistlib
import shlex
import shutil
import subprocess
import sys
import tempfile


APP = Path(__file__).resolve().parents[1] / 'app'


def run(command, capture=False):
    print('+ ' + shlex.join(str(part) for part in command), flush=True)
    return subprocess.run(
        command, cwd=APP, check=True, text=True,
        stdout=subprocess.PIPE if capture else None,
        stderr=subprocess.STDOUT if capture else None,
    ).stdout


def device_command(device, *arguments):
    # devicectl documents its JSON files as the supported scripting interface.
    with tempfile.TemporaryDirectory(prefix='campus-dynasty-device-') as directory:
        output = Path(directory) / 'result.json'
        timeout = '300' if arguments[0] in ('copy', 'install') else '30'
        # Launch treats everything after the bundle ID as app arguments.
        run(['xcrun', 'devicectl', 'device', *arguments[:2], '--device', device,
             '--timeout', timeout, '--json-output', str(output), *arguments[2:]])
        with output.open() as stream:
            return json.load(stream)['result']


def select_device(requested):
    devices = json.loads(run(['flutter', 'devices', '--machine'], capture=True))
    phones = [device for device in devices
              if device.get('targetPlatform') == 'ios' and not device.get('emulator')]
    if requested:
        phones = [device for device in phones if device['id'] == requested]
    if len(phones) != 1:
        available = '\n'.join(f"  {device['name']}: {device['id']}" for device in devices
                              if device.get('targetPlatform') == 'ios' and not device.get('emulator'))
        raise RuntimeError('Connect and unlock one iPhone, or select it with --device DEVICE_ID.\n'
                           + (available or 'No physical iOS devices found.'))
    print(f"Using {phones[0]['name']} ({phones[0]['id']}).", flush=True)
    return phones[0]['id']


def installed(device, bundle_id):
    return bool(device_command(device, 'info', 'apps', '--bundle-id', bundle_id)['apps'])


def deploy(device, bundle, bundle_id):
    backup = None
    saves = set()
    if installed(device, bundle_id):
        backup_root = APP / 'build' / 'iphone-backups'
        backup_root.mkdir(parents=True, exist_ok=True)
        backup = Path(tempfile.mkdtemp(
            prefix=datetime.now().strftime('%Y%m%d-%H%M%S-'), dir=backup_root))
        documents = backup / 'Documents'
        print(f'Backing up Documents to {documents}', flush=True)
        device_command(device, 'copy', 'from', '--source', 'Documents',
                       '--destination', str(documents), '--domain-type', 'appDataContainer',
                       '--domain-identifier', bundle_id)
        if not documents.is_dir():
            raise RuntimeError('Documents backup is missing; installation stopped.')
        saves = {path.name for path in (documents / 'saves').glob('*')
                 if path.is_file() and path.name.endswith(('.meta.json', '.save.gz'))}
        print(f'Backup complete ({len(saves)} save files).', flush=True)

    device_command(device, 'install', 'app', str(bundle))
    if not installed(device, bundle_id):
        raise RuntimeError('Installation was not confirmed on the iPhone.')
    if saves:
        files = device_command(device, 'info', 'files', '--domain-type', 'appDataContainer',
                               '--domain-identifier', bundle_id, '--subdirectory',
                               'Documents/saves', '--no-recurse')['files']
        missing = saves - {entry['name'] for entry in files}
        if missing:
            raise RuntimeError(f'Save files missing after installation: {", ".join(sorted(missing))}. '
                               f'Backup retained at {backup}')
        print(f'Confirmed all {len(saves)} save files remain on the iPhone.', flush=True)

    try:
        device_command(device, 'process', 'launch', bundle_id)
    except subprocess.CalledProcessError:
        print('\nThe app is installed, but launch failed. If the error says Locked, unlock your '
              'iPhone and tap Campus Dynasty. No rebuild is needed.', file=sys.stderr)
        print('To retry launch from Terminal:\n' + shlex.join([
            'xcrun', 'devicectl', 'device', 'process', 'launch', '--device', device, bundle_id,
        ]), file=sys.stderr)
        raise
    print('\nCampus Dynasty installed and launched successfully.', flush=True)
    if backup:
        print(f'Save backup: {backup / "Documents"}', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--device', metavar='DEVICE_ID', help='select a device when several are connected')
    parser.add_argument('--skip-build', action='store_true', help='install the existing signed release build')
    args = parser.parse_args()
    if sys.platform != 'darwin':
        raise RuntimeError('iPhone installation requires macOS and Xcode.')
    for executable in ('flutter', 'xcrun'):
        if shutil.which(executable) is None:
            raise RuntimeError(f'{executable} is missing from PATH.')

    print('Connect your iPhone and keep it unlocked during installation and launch.', flush=True)
    print('Close Campus Dynasty before the save backup starts.', flush=True)
    device = select_device(args.device)
    if not args.skip_build:
        ios_build = APP / 'build' / 'ios'
        if ios_build.exists():
            # Nix-store Flutter copies read-only artifacts (e.g. Flutter.framework.dSYM)
            # that Flutter then cannot delete on the next build.
            run(['chmod', '-R', 'u+w', str(ios_build)])
        run(['flutter', 'build', 'ios', '--release'])
    bundle = APP / 'build' / 'ios' / 'iphoneos' / 'Runner.app'
    if not (bundle / 'Info.plist').is_file():
        raise RuntimeError('No iOS release build found. Run again without --skip-build.')
    with (bundle / 'Info.plist').open('rb') as stream:
        bundle_id = plistlib.load(stream)['CFBundleIdentifier']
    deploy(device, bundle, bundle_id)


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
