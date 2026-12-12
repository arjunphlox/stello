#!/bin/bash
# Archive Senapso (Release) with the RELEASED Xcode and, with "upload", send it to
# App Store Connect for TestFlight. Never installs or launches anything.
#
#   scripts/testflight.sh ios archive      # archive + export check only (no upload)
#   scripts/testflight.sh macos upload     # archive + upload to App Store Connect
#
# Beta Xcode builds are refused for external testers, so this uses
# /Applications/Xcode.app (override with XCODE_APP=/path/Xcode.app).
# Build numbers: Xcode's export raises them (manageAppVersionAndBuildNumber).
# Uploading needs an Apple ID for team 69E4GPJ74B signed in under Xcode › Settings › Accounts.
set -euo pipefail

PLATFORM="${1:?ios or macos}"
MODE="${2:?archive or upload}"
XCODE_APP="${XCODE_APP:-/Applications/Xcode.app}"
export DEVELOPER_DIR="$XCODE_APP/Contents/Developer"

case "$PLATFORM" in
  ios)   DEST='generic/platform=iOS' ;;
  macos) DEST='generic/platform=macOS' ;;
  *) echo "platform must be ios or macos" >&2; exit 1 ;;
esac
case "$MODE" in
  archive) EXPORT_DEST=export ;;
  upload)  EXPORT_DEST=upload ;;
  *) echo "mode must be archive or upload" >&2; exit 1 ;;
esac

VERSION="$(xcodebuild -version | sed -n 1p)"
case "$VERSION" in
  *beta*|*Beta*) echo "Refusing: $XCODE_APP is a beta ($VERSION)." >&2; exit 1 ;;
esac
echo "Using $VERSION at $XCODE_APP"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/senapso-testflight-XXXX)"
ARCHIVE="$WORK/Senapso-$PLATFORM.xcarchive"
OPTS="$WORK/ExportOptions.plist"

cat > "$OPTS" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>$EXPORT_DEST</string>
	<key>teamID</key><string>69E4GPJ74B</string>
	<key>signingStyle</key><string>automatic</string>
	<key>manageAppVersionAndBuildNumber</key><true/>
	<key>uploadSymbols</key><true/>
	<key>testFlightInternalTestingOnly</key><false/>
</dict>
</plist>
EOF

xcodebuild -project "$ROOT/apple/Senapso/Senapso.xcodeproj" -scheme Senapso \
  -configuration Release -destination "$DEST" \
  -archivePath "$ARCHIVE" -derivedDataPath "$WORK/dd" \
  -allowProvisioningUpdates archive

xcodebuild -exportArchive -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$OPTS" -exportPath "$WORK/export" \
  -allowProvisioningUpdates

echo "Done ($PLATFORM, $MODE). Work folder: $WORK"
