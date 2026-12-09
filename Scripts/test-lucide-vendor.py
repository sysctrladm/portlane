#!/usr/bin/env python3
"""Fixture tests for the vendor manifest, not an upstream authenticity test."""
import importlib.util
import json
from pathlib import Path
import re
import tempfile
import unittest
from contextlib import redirect_stdout
import io

spec = importlib.util.spec_from_file_location('vendor', Path(__file__).with_name('lucide-vendor.py'))
v = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)


class VendorTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.artwork = self.root / v.ARTWORK
        self.license = self.root / v.LICENSE
        self.vendor = self.root / 'vendor'
        self.out = self.root / 'out'
        mapping = re.findall(r'case \.(\w+): return "([a-z0-9-]+)"', (v.ROOT / v.INPUTS[0]).read_text())
        self.artwork.write_text(f'// Generated from lucide-static@{v.VERSION}; do not edit.\n' + '\n'.join(f'case .{key}: return [ // {name}; SHA256 ' + '1'*64 for key, name in mapping))
        self.license.write_text(f'Portlane interface artwork — lucide-static@{v.VERSION}\nISC / MIT\nInput tarball SHA-256: ' + '0'*64 + '\n')
        with redirect_stdout(io.StringIO()):
            v.export(self.artwork, self.license, self.vendor)

    def install(self):
        with redirect_stdout(io.StringIO()):
            v.install(self.vendor, self.out / v.ARTWORK, self.out / v.LICENSE)

    def test_roundtrip(self):
        self.install()
        self.assertEqual(self.artwork.read_bytes(), (self.out / v.ARTWORK).read_bytes())
        self.assertEqual(self.license.read_bytes(), (self.out / v.LICENSE).read_bytes())

    def test_tampered_artwork_rejected(self):
        path = self.vendor / v.ARTWORK
        path.write_text(path.read_text() + '\n// changed')
        with self.assertRaises(ValueError):
            self.install()
        self.assertFalse((self.out / v.ARTWORK).exists())

    def test_missing_license_rejected(self):
        (self.vendor / v.LICENSE).unlink()
        with self.assertRaises(FileNotFoundError):
            self.install()

    def test_stale_mapping_or_generator_digest_rejected(self):
        path = self.vendor / v.MANIFEST
        manifest = json.loads(path.read_text())
        manifest['inputs'][v.INPUTS[0]] = 'a'*64
        path.write_text(json.dumps(manifest))
        with self.assertRaises(ValueError):
            self.install()

    def test_wrong_version_rejected(self):
        self.artwork.write_text(self.artwork.read_text().replace(v.VERSION, '0.0.0'))
        with self.assertRaises(ValueError):
            v.export(self.artwork, self.license, self.root / 'bad')


if __name__ == '__main__':
    unittest.main()
