#!/bin/zsh
# Builds PoEPriceCheck.app into ~/Applications and signs it with your Apple Development identity
# (a stable signature keeps the Screen Recording permission across rebuilds).
#   scripts/build_app.sh                 build + install
#   scripts/build_app.sh --refresh-data  refresh the PoE 2 OCR dictionary first
set -euo pipefail
cd "$(dirname "$0")/.."

SCRATCH="$HOME/Library/Caches/PoEPriceCheck/build"   # outside iCloud Desktop: Finder xattrs break codesign
APP="$HOME/Applications/PoEPriceCheck.app"
BUNDLE_ID="io.github.poepricecheck"
# Optional machine-specific overrides (git-ignored), e.g. BUNDLE_ID=... to keep existing permission grants.
[[ -f scripts/local.env ]] && source scripts/local.env
if [[ "${1:-}" == "--refresh-data" ]]; then
  mkdir -p .cache
  for data in items stats; do
    curl -fsS -A "PoEPriceCheck/0.1 (macOS OCR)" -o ".cache/$data.json" "https://www.pathofexile.com/api/trade2/data/$data"
  done
  curl -fsS -o .cache/bases.json https://repoe-fork.github.io/poe2/base_items.min.json
  python3 -I tools/ocr_data.py .cache/items.json .cache/stats.json .cache/bases.json > .cache/poe2.json
  mv .cache/poe2.json Data/poe2.json
fi

swift build -c release --scratch-path "$SCRATCH" --product PoEPriceCheck
BIN="$(swift build -c release --scratch-path "$SCRATCH" --show-bin-path)/PoEPriceCheck"

# Finish and verify the replacement before stopping a working installation.
DEST="$APP"
mkdir -p "$(dirname "$DEST")"
STAGE="$(mktemp -d "$(dirname "$DEST")/.poe-build.XXXXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/PoEPriceCheck.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PoEPriceCheck"
cp Data/poe2.json "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>PoEPriceCheck</string>
  <key>CFBundleDisplayName</key><string>PoE Price Check</string>
  <key>CFBundleExecutable</key><string>PoEPriceCheck</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M)</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSScreenCaptureUsageDescription</key><string>Reads the hovered PoE 2 tooltip for Exiled Exchange 2 or the clipboard.</string>
</dict>
</plist>
PLIST

IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')"
xattr -cr "$APP"
codesign --force --sign "${IDENTITY:--}" --identifier "$BUNDLE_ID" --timestamp=none "$APP"
codesign --verify --verbose=1 "$APP"
pkill -x PoEPriceCheck 2>/dev/null || true
if [[ -d "$DEST" ]]; then mv "$DEST" "$STAGE/previous.app"; fi
if ! mv "$APP" "$DEST"; then
  [[ ! -d "$STAGE/previous.app" ]] || mv "$STAGE/previous.app" "$DEST"
  exit 1
fi
echo "Installed $DEST"
