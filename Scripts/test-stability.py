#!/usr/bin/env python3
"""Regression tests for the release-input stability gate, without network access."""
import importlib.util
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('stability', Path(__file__).with_name('check-stability.py'))
stability = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stability)


class StabilityTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for name in ('Package.swift', 'Package.resolved', 'Resources/Info.plist', '.github/workflows/build.yml', '.github/workflows/publish-historical.yml', 'Scripts/build.sh', 'Scripts/package.sh', 'Scripts/prepare-lucide.sh', 'Scripts/generate-lucide-artwork.py', 'Scripts/lucide-vendor.py', 'Scripts/bundle-fonts.sh', *stability.REQUIREMENTS):
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(stability.ROOT / name, target)

    def edit(self, name, old, new):
        p = self.root / name
        text = p.read_text()
        self.assertIn(old, text)
        p.write_text(text.replace(old, new))

    def reject(self):
        with self.assertRaises(ValueError):
            stability.validate(self.root)

    def test_approved_inputs(self):
        stability.validate(self.root)

    def test_wrong_bundle_identifier(self):
        self.edit('Resources/Info.plist', 'ir.rootprompt.portlane', 'com.portlane.client')
        self.reject()

    def test_swiftpm_v3_preserves_pins(self):
        p = self.root / 'Package.resolved'
        lock = json.loads(p.read_text())
        lock['version'] = 3
        lock['originHash'] = '0' * 64
        p.write_text(json.dumps(lock))
        stability.validate(self.root)

    def test_prerelease_dependency(self):
        self.edit('Package.resolved', '1.10.1', '1.10.2-beta.1')
        self.reject()

    def test_changed_revision(self):
        self.edit('Package.resolved', stability.PINS['swiftterm'][2], '0' * 40)
        self.reject()

    def test_branch_dependency(self):
        self.edit('Package.swift', 'exact: "1.10.1"', 'branch: "main"')
        self.reject()

    def test_new_dependency(self):
        self.edit('Package.swift', 'exact: "1.10.1")]', 'exact: "1.10.1"), .package(url: "https://example.invalid/new", exact: "1.0.0")]')
        self.reject()

    def test_unhashed_python(self):
        self.edit('Scripts/lucide-requirements.txt', ' --hash=sha256:445af2eab030a16b9171ea8bdda7ebf7d96bda2df88ee182a464252f6e05e20d', '')
        self.reject()

    def test_unreviewed_python(self):
        self.edit('Scripts/dmg-requirements.txt', 'ds_store==1.3.4', 'ds_store==1.4.0rc1')
        self.reject()

    def test_changed_runner(self):
        self.edit('.github/workflows/build.yml', 'ubuntu-24.04', 'ubuntu-latest')
        self.reject()

    def test_action_tag(self):
        self.edit('.github/workflows/build.yml', stability.ACTIONS['actions/checkout'], 'main')
        self.reject()

    def test_unreviewed_workflow(self):
        (self.root / '.github/workflows/other.yml').write_text('name: unreviewed\n')
        self.reject()

    def test_modified_historical_workflow(self):
        self.edit('.github/workflows/publish-historical.yml', 'contents: write', 'contents: read')
        self.reject()

    def test_missing_historical_workflow(self):
        (self.root / '.github/workflows/publish-historical.yml').unlink()
        self.reject()

    def test_missing_toolchain_check(self):
        self.edit('Scripts/build.sh', 'python3 Scripts/check-stability.py --toolchain', 'echo skip')
        self.reject()

    def test_experimental_flag(self):
        self.edit('Scripts/build.sh', 'swift build --force-resolved-versions', 'swift build -Xswiftc -enable-experimental-feature --force-resolved-versions')
        self.reject()

    def test_missing_checksum_enforcement(self):
        self.edit('Scripts/prepare-lucide.sh', '--require-hashes', '')
        self.reject()

    def test_prerelease_xcode(self):
        with patch.object(stability.sys, 'platform', 'darwin'), patch.object(stability.subprocess, 'check_output', return_value='Xcode 16.4 beta\nBuild version 16F6\n'):
            with self.assertRaisesRegex(ValueError, 'Expected Xcode'):
                stability.validate_toolchain()

    def test_toolchain_mismatch(self):
        with patch.object(stability.sys, 'platform', 'darwin'), patch.object(stability.subprocess, 'check_output', side_effect=['Xcode 16.4\nBuild version 16F6\n', 'Apple Swift version 6.1.2 (stable)\n', 'Apple Swift version 6.2.0 (stable)\n']):
            with self.assertRaisesRegex(ValueError, 'PATH swift differs'):
                stability.validate_toolchain()

    def test_approved_toolchain_mock(self):
        swift = 'Apple Swift version 6.1.2 (swiftlang-6.1.2.1.2 clang-1700.0.13.5)\n'
        with patch.object(stability.sys, 'platform', 'darwin'), patch.object(stability.subprocess, 'check_output', side_effect=['Xcode 16.4\nBuild version 16F6\n', swift, swift]):
            stability.validate_toolchain()


if __name__ == '__main__':
    unittest.main()
