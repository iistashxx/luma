#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != "Darwin" ]] || ! command -v xcodebuild >/dev/null; then
    echo "Use a Mac with Xcode 26+ or the included GitHub Actions workflow." >&2
    exit 1
fi
xcodebuild -version
SDK="$(xcrun --sdk iphoneos --show-sdk-version)"
if [[ "${SDK%%.*}" -lt 26 ]]; then
    echo "Luma requires the iOS 26 SDK or newer." >&2
    exit 1
fi
plutil -lint Luma/Info.plist Luma/PrivacyInfo.xcprivacy
OUT="$PWD/build"
mkdir -p "$OUT"
WORK="$(mktemp -d "$OUT/Package.XXXXXXXX")"
xcodebuild -project Luma.xcodeproj -scheme Luma -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$OUT/DerivedData" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    ONLY_ACTIVE_ARCH=NO build
APP="$OUT/DerivedData/Build/Products/Release-iphoneos/Luma.app"
test -f "$APP/Luma"
test -f "$APP/Assets.car"
test -f "$APP/PrivacyInfo.xcprivacy"
xcrun lipo "$APP/Luma" -verify_arch arm64
mkdir -p "$WORK/Payload"
ditto "$APP" "$WORK/Payload/Luma.app"
(cd "$WORK" && /usr/bin/zip -qry "Luma.ipa" Payload)
unzip -tq "$WORK/Luma.ipa"
mv "$WORK/Luma.ipa" "$OUT/Luma.ipa"
echo "Unsigned IPA ready: $OUT/Luma.ipa"
