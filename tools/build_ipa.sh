#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
python3 tools/gen_branding.py --out-dir AppNew/ThreeOneOSFive/helpers
xcodebuild \
  -project AppNew/ThreeOneOSFive.xcodeproj \
  -scheme ZUBIAIM \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/ZUBIAIM.xcarchive \
  -clonedSourcePackagesDirPath build/SourcePackages \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  archive 2>&1 | tee build/xcodebuild.log
python3 tools/package_ipa.py
