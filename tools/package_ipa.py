#!/usr/bin/env python3
"""Package the compiled iOS archive; never create an IPA from source files."""
import hashlib
import json
import plistlib
import struct
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
app = root / 'build/ZUBIAIM.xcarchive/Products/Applications/ZUBIAIM.app'
assert app.is_dir(), f'Compiled app is missing: {app}'
with (app / 'Info.plist').open('rb') as stream:
    info = plistlib.load(stream)
assert info['CFBundleDisplayName'] == 'ZUBI AIM', info
assert info['CFBundleIdentifier'] == 'com.apple.mobile.MobileHouseArrest'
binary = app / info['CFBundleExecutable']
with binary.open('rb') as stream:
    magic, cpu = struct.unpack('<II', stream.read(8))
assert magic == 0xFEEDFACF and cpu == 0x0100000C, 'Expected a compiled ARM64 Mach-O'
assert (app / 'Assets.car').is_file(), 'Compiled assets are missing'
output = root / 'build/ZUBI_AIM.ipa'
with zipfile.ZipFile(output, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
    for item in sorted(app.rglob('*')):
        if item.is_file():
            archive.write(item, 'Payload/ZUBIAIM.app/' + item.relative_to(app).as_posix())
with zipfile.ZipFile(output) as archive:
    assert archive.testzip() is None
report = {
    'name': info['CFBundleDisplayName'],
    'bundle_id': info['CFBundleIdentifier'],
    'version': info['CFBundleShortVersionString'],
    'build': info['CFBundleVersion'],
    'executable': info['CFBundleExecutable'],
    'architecture': 'arm64',
    'signing': 'unsigned; sign before installation',
    'device_tested': False,
    'bytes': output.stat().st_size,
    'sha256': hashlib.sha256(output.read_bytes()).hexdigest(),
}
(root / 'build/build-report.json').write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps(report, indent=2))
