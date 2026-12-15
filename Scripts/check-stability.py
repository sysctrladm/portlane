#!/usr/bin/env python3
"""Fail-closed preflight for Portlane's reviewed release inputs (stdlib only).

This is a repository policy check, not a vulnerability scanner or API audit.
Changing a dependency/toolchain requires a reviewed update to this allowlist.
"""
import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
XCODE_DIR = '/Applications/Xcode_16.4.app/Contents/Developer'
XCODE_OUTPUT = 'Xcode 16.4\nBuild version 16F6'
SWIFT_VERSION = '6.1.2'
STABLE = re.compile(r'\d+\.\d+\.\d+\Z')
PINS = {
    'swiftterm': ('https://github.com/migueldeicaza/SwiftTerm.git', '1.10.1', '5c83a9d214e7354697624c11deb4e488bdcfabad'),
    'swift-argument-parser': ('https://github.com/apple/swift-argument-parser', '1.8.2', '6a52f3251125d74daf04fcbd5e6f08a75d074382'),
}
ACTIONS = {
    'actions/checkout': 'd23441a48e516b6c34aea4fa41551a30e30af803',
    'actions/upload-artifact': 'cf430e030ddbb5b0abf93d22962f4752f3646cd9',
}
REQUIREMENTS = {
    'Scripts/dmg-requirements.txt': {
        'ds_store==1.3.4 --hash=sha256:6d8ae662921846c96b03c244a92aab19a5b4fb3d9cada118fc83cace9250f049',
        'mac_alias==2.2.4 --hash=sha256:c20f95f75d7f966dd8ea2f84c317d4ff4abee0db9cc8a13b454891c15aa04226',
    },
    'Scripts/lucide-requirements.txt': {
        'fonttools @ https://files.pythonhosted.org/packages/2c/47/c99d5268f354002ce80f8d029cd9d7d872969da1de8b93d32de4dc56d6f4/fonttools-4.63.0-py3-none-any.whl --hash=sha256:445af2eab030a16b9171ea8bdda7ebf7d96bda2df88ee182a464252f6e05e20d',
    },
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def validate(root):
    def read(name):
        return (root / name).read_text(encoding='utf-8')

    lock = json.loads(read('Package.resolved'))
    # SwiftPM can rewrite v2 to v3 when resolving with a newer stable toolchain.
    # The dependency identities, URLs, versions and revisions must still match.
    require(lock.get('version') in (2, 3), 'Unexpected Swift lockfile format; review the migration.')
    actual = {}
    for pin in lock['pins']:
        state = pin['state']
        require(pin.get('kind') == 'remoteSourceControl', 'Unapproved Swift dependency kind.')
        require(set(state) == {'version', 'revision'} and STABLE.fullmatch(state['version']), 'Swift dependency must be an exact final release, not a branch or prerelease.')
        require(pin['identity'] not in actual, 'Duplicate Swift pin.')
        actual[pin['identity']] = (pin['location'], state['version'], state['revision'])
    require(actual == PINS, 'Swift dependency versions/revisions differ from the reviewed allowlist.')
    manifest = read('Package.swift')
    direct = re.findall(r'\.package\s*\(\s*url:\s*"([^"]+)"\s*,\s*exact:\s*"([^"]+)"\s*\)', manifest)
    require(direct == [(PINS['swiftterm'][0], PINS['swiftterm'][1])] and len(re.findall(r'\.package\s*\(', manifest)) == len(direct), 'Swift manifest requires reviewed exact release dependencies.')
    for name, approved in REQUIREMENTS.items():
        lines = [line.strip() for line in read(name).splitlines() if line.strip() and not line.lstrip().startswith('#')]
        require(set(lines) == approved and len(lines) == len(approved), f'Unapproved or unhashed Python requirement: {name}')
    # The current workflow uses a deliberately simple, line-oriented YAML subset.
    # Reject unreviewed workflows rather than attempting to parse arbitrary YAML.
    workflows = sorted(p.name for p in (root / '.github/workflows').iterdir() if p.suffix in ('.yml', '.yaml'))
    require(workflows == ['build.yml', 'publish-historical.yml'], 'New workflow requires stability review.')
    # The one additional, reviewed historical publisher is pinned in full.
    # Any modification requires a fresh review; no general workflow bypass.
    historical = read('.github/workflows/publish-historical.yml')
    require(hashlib.sha256(historical.encode('utf-8')).hexdigest() == '2adf2ccd318f1c98c68252532f311a732d7280147f44a2f6a4d703948aa96b64',
            'Historical publishing workflow differs from the reviewed version.')
    workflow = read('.github/workflows/build.yml')
    runners = re.findall(r'^\s*runs-on:\s*([^\s#]+)', workflow, re.M)
    require(runners == ['macos-15', 'ubuntu-24.04'], 'Runner labels must be the reviewed fixed OS versions.')
    refs = re.findall(r'^\s*(?:-\s*)?uses:\s*([^\s#]+)', workflow, re.M)
    approved_refs = {f'{name}@{sha}' for name, sha in ACTIONS.items()}
    require(set(refs) == approved_refs and all(refs.count(ref) == count for ref, count in [(f'actions/checkout@{ACTIONS["actions/checkout"]}', 1), (f'actions/upload-artifact@{ACTIONS["actions/upload-artifact"]}', 3)]), 'GitHub Actions must match the reviewed release commit SHAs.')
    require(f'xcode-select --switch {XCODE_DIR}' in workflow and 'python3 Scripts/check-stability.py --toolchain' in workflow, 'Missing approved toolchain selection or validation.')
    require(workflow.index('python3 Scripts/check-stability.py --toolchain') < workflow.index('swift test --force-resolved-versions'), 'Stability check must precede the build/tests.')
    require(workflow.count('archive: true') == 3, 'Preserve zipped artifact semantics for gh run download.')
    for name in ('Scripts/build.sh', 'Scripts/package.sh'):
        require('python3 Scripts/check-stability.py --toolchain' in read(name), f'Missing release preflight: {name}')
    for name in ('Scripts/prepare-lucide.sh', 'Scripts/package.sh'):
        script = read(name)
        reqfile = 'Scripts/lucide-requirements.txt' if 'lucide' in name else 'Scripts/dmg-requirements.txt'
        require('--require-hashes' in script and '--only-binary=:all:' in script and f'-r {reqfile}' in script, f'Hash-locked wheel installation required: {name}')
    lucide = read('Scripts/prepare-lucide.sh')
    require(re.search(r'^version=0\.468\.0$', lucide, re.M) and 'npm pack "lucide-static@$version" --ignore-scripts' in lucide, 'Lucide must use the reviewed numbered package with scripts disabled.')
    require('VERSION = "0.468.0"' in read('Scripts/generate-lucide-artwork.py') and "VERSION = '0.468.0'" in read('Scripts/lucide-vendor.py'), 'Lucide version mismatch.')
    fonts = read('Scripts/bundle-fonts.sh')
    for token in ('JetBrainsMono/releases/download/v2.304/JetBrainsMono-2.304.zip', '6f6376c6ed2960ea8a963cd7387ec9d76e3f629125bc33d1fdcd7eb7012f7bbf', 'FiraCode/releases/download/6.2/Fira_Code_v6.2.zip', '0949915ba8eb24d89fd93d10a7ff623f42830d7c5ffc3ecbf960e4ecad3e3e79', 'shasum -a 256 -c -'):
        require(token in fonts, 'Unreviewed font release or checksum verification removed.')
    for name in ['Package.swift', '.github/workflows/build.yml', 'Scripts/build.sh', 'Scripts/package.sh', 'Scripts/prepare-lucide.sh']:
        require(not re.search(r'enable[-_](?:experimental|upcoming)|enable(?:Experimental|Upcoming)Feature|--pre(?:\s|$)|--allow-prerelease', read(name), re.M), f'Experimental or prerelease opt-in in {name}')
    with (root / 'Resources/Info.plist').open('rb') as file:
        info = plistlib.load(file)
    require(info['CFBundleIdentifier'] == 'ir.rootprompt.portlane', 'Unexpected application bundle identifier.')
    require(STABLE.fullmatch(info['CFBundleShortVersionString']) and re.fullmatch(r'\d+', info['CFBundleVersion']), 'Application version/build must be numeric.')


def validate_toolchain():
    require(sys.platform == 'darwin', 'Release toolchain verification requires macOS.')
    require(sys.version_info.releaselevel == 'final' and (3, 11) <= sys.version_info[:2] < (4, 0), 'Use a supported final Python 3 release (3.11 or newer; review EOL annually).')
    def output(*args):
        return subprocess.check_output(args, text=True, stderr=subprocess.STDOUT).strip()
    xcode = output('xcodebuild', '-version')
    require(xcode == XCODE_OUTPUT, f'Expected Xcode 16.4 (16F6); select {XCODE_DIR}. Found {xcode!r}.')
    swift = output('xcrun', 'swift', '--version')
    require(re.search(r'Apple Swift version 6\.1\.2\s', swift) and not re.search(r'\b(?:beta|snapshot|nightly|development|release candidate)\b', swift, re.I), 'Expected the final Apple Swift 6.1.2 toolchain.')
    # build.sh invokes swift on PATH, so verify that tool as well.
    require(output('swift', '--version') == swift, 'PATH swift differs from the selected Xcode swift.')
    print(xcode)
    print(swift)
    print(f'Python {sys.version.split()[0]}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--toolchain', action='store_true', help='also validate the native release toolchain')
    args = parser.parse_args()
    try:
        validate(ROOT)
        if args.toolchain:
            validate_toolchain()
    except (ValueError, KeyError, TypeError, OSError, subprocess.SubprocessError) as error:
        print(f'Stability check FAILED: {error}', file=sys.stderr)
        return 1
    print('Stability check passed (reviewed pins and build policy' + ('; native toolchain verified' if args.toolchain else '; static checks only') + ').')
    return 0


if __name__ == '__main__':
    sys.exit(main())
