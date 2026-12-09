#!/usr/bin/env python3
"""Export or install the exact generated Lucide code and attribution.

The manifest detects accidental file, mapping and generator changes. It is not
an authenticity signature: only commit vendor files produced by trusted CI or
from the pinned upstream npm package using prepare-lucide.sh.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil

ROOT = Path(__file__).resolve().parents[1]
VERSION = '0.468.0'
ARTWORK = 'LucideArtwork.generated.swift'
LICENSE = 'InterfaceIcons-LICENSE.txt'
MANIFEST = 'manifest.json'
INPUTS = ('Sources/PortlaneCore/CreationMenuGlyph.swift', 'Scripts/generate-lucide-artwork.py')


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def validate_content(artwork, license):
    source = artwork.read_text(encoding='utf-8')
    attribution = license.read_text(encoding='utf-8')
    if not source.startswith(f'// Generated from lucide-static@{VERSION}; do not edit.\n'):
        raise ValueError('Incorrect Lucide generated source version')
    expected = re.findall(r'case \.(\w+): return "([a-z0-9-]+)"', (ROOT / INPUTS[0]).read_text())
    actual = re.findall(r'case \.(\w+): return \[ // ([a-z0-9-]+); SHA256 [a-f0-9]{64}', source)
    if len(expected) != 42 or actual != expected:
        raise ValueError('Lucide mapping mismatch: regenerate the complete artwork')
    if not attribution.startswith(f'Portlane interface artwork — lucide-static@{VERSION}\n') or 'ISC' not in attribution or 'MIT' not in attribution:
        raise ValueError('Missing upstream Lucide attribution')
    if not re.search(r'^Input tarball SHA-256: [a-f0-9]{64}$', attribution, re.MULTILINE):
        raise ValueError('Missing upstream archive digest')


def expected_manifest(artwork, license):
    return {'version': VERSION,
            'inputs': {path: digest(ROOT / path) for path in INPUTS},
            'files': {ARTWORK: digest(artwork), LICENSE: digest(license)}}


def export(artwork, license, destination):
    validate_content(artwork, license)
    manifest = expected_manifest(artwork, license)
    destination.mkdir(parents=True, exist_ok=True)
    for source, filename in ((artwork, ARTWORK), (license, LICENSE)):
        shutil.copyfile(source, destination / filename)
    (destination / MANIFEST).write_text(json.dumps(manifest, indent=2, sort_keys=True) + '\n', encoding='utf-8')
    print(f'Exported verified-mapping Lucide {VERSION} build inputs to {destination}.')


def install(directory, artwork, license):
    source_artwork, source_license = directory / ARTWORK, directory / LICENSE
    validate_content(source_artwork, source_license)
    manifest = json.loads((directory / MANIFEST).read_text(encoding='utf-8'))
    if manifest != expected_manifest(source_artwork, source_license):
        raise ValueError('Lucide vendor checksum or build input mismatch; regenerate from upstream')
    for source, target in ((source_artwork, artwork), (source_license, license)):
        target.parent.mkdir(parents=True, exist_ok=True)
        temporary = target.with_suffix(target.suffix + '.tmp')
        shutil.copyfile(source, temporary)
        temporary.replace(target)
    print(f'Installed Lucide {VERSION} from local verified-mapping vendor files (no npm/PyPI download).')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['export', 'install'])
    parser.add_argument('directory', type=Path)
    parser.add_argument('--artwork', type=Path, default=ROOT / 'Sources/Portlane' / ARTWORK)
    parser.add_argument('--license', type=Path, default=ROOT / '.build/lucide-inputs' / LICENSE)
    args = parser.parse_args()
    if args.action == 'export':
        export(args.artwork, args.license, args.directory)
    else:
        install(args.directory, args.artwork, args.license)


if __name__ == '__main__':
    main()
