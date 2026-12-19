#!/bin/zsh
# Install the menu bar wrapper. Never change EE2 or macOS privacy settings.
#   scripts/build_app.sh                 build + install
#   scripts/build_app.sh --refresh-data  refresh the PoE 2 OCR dictionary first
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="EE2 on GeForce NOW"
PRODUCT=EE2OnGeForceNOW
VERSION=0.2.3
SCRATCH="$HOME/Library/Caches/$PRODUCT/build"
APP="$HOME/Applications/$NAME.app"
# Keep the prior bundle ID so builds signed with the same certificate can retain grants.
BUNDLE_ID="io.github.poepricecheck"
# Optional machine-specific overrides (git-ignored), e.g. BUNDLE_ID=... to keep existing permission grants.
[[ -f scripts/local.env ]] && source scripts/local.env
if [[ "${1:-}" == "--refresh-data" ]]; then
  mkdir -p .cache
  for data in items stats; do
    curl -fsS -A "EE2OnGeForceNOW/$VERSION (macOS OCR)" -o ".cache/$data.json" "https://www.pathofexile.com/api/trade2/data/$data"
  done
  curl -fsS -o .cache/bases.json https://repoe-fork.github.io/poe2/base_items.min.json
  python3 -I tools/ocr_data.py .cache/items.json .cache/stats.json .cache/bases.json > .cache/poe2.json
  mv .cache/poe2.json Data/poe2.json
fi

swift build -c release --scratch-path "$SCRATCH" --product "$PRODUCT"
BIN="$(swift build -c release --scratch-path "$SCRATCH" --show-bin-path)/$PRODUCT"

# Finish and verify the replacement before stopping a working installation.
DEST="$APP"
mkdir -p "$(dirname "$DEST")"
STAGE="$(mktemp -d "$(dirname "$DEST")/.ee2-build.XXXXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/$NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$PRODUCT"
cp Data/poe2.json "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleExecutable</key><string>$PRODUCT</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$(date -r "$BIN" +%Y%m%d%H%M)</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSScreenCaptureUsageDescription</key><string>Reads the hovered PoE 2 tooltip for Exiled Exchange 2 or the clipboard.</string>
</dict>
</plist>
PLIST

# Pin SIGNING_IDENTITY in scripts/local.env if you have multiple certificates.
if [[ -z "${SIGNING_IDENTITY:-}" ]]; then
  SIGNING_IDENTITY="$(security find-identity -v -p codesigning | awk '/"Apple Development:/ && !found {print $2; found=1}')"
fi
xattr -cr "$APP"
codesign --force --sign "${SIGNING_IDENTITY:--}" --identifier "$BUNDLE_ID" --timestamp=none "$APP"
codesign --verify --strict --verbose=1 "$APP"
if [[ "${SIGNING_IDENTITY:--}" == "-" ]]; then
  echo "Ad hoc signature. After rebuilding, macOS may reject old grants even when enabled."
  echo "Check Screen Recording, Input Monitoring and optional Accessibility in the menu bar."
else
  echo "Signed with a code signing identity. Use the same identity for future builds."
fi

# Stop just the copy we are replacing, including when APP is overridden.
stop_installed_copy() {
  local pid
  for pid in $(pgrep -x "$2" || true); do
    if [[ "$(ps -ww -p "$pid" -o comm= 2>/dev/null)" == "$1/Contents/MacOS/$2" ]]; then
      kill "$pid" || true
    fi
  done
}

# Archive the renamed 0.1 wrapper. Leave unrelated PoEPriceCheck installs alone.
LEGACY="$HOME/Applications/PoEPriceCheck.app"
PLIST="$LEGACY/Contents/Info.plist"
BACKUP=""
if [[ "$DEST" == "$HOME/Applications/$NAME.app" && -d "$LEGACY" && ! -L "$LEGACY" &&
      "$(plutil -extract CFBundleIdentifier raw "$PLIST" 2>/dev/null)" == "$BUNDLE_ID" &&
      "$(plutil -extract NSScreenCaptureUsageDescription raw "$PLIST" 2>/dev/null)" == *"Exiled Exchange 2"* ]]; then
  BACKUPS="$HOME/Library/Application Support/$NAME/Backups"
  mkdir -p "$BACKUPS"
  BACKUP="$BACKUPS/PoEPriceCheck-$(date +%Y%m%d%H%M%S).zip"
  ditto -c -k --keepParent "$LEGACY" "$BACKUP"
  unzip -tq "$BACKUP"
fi

stop_installed_copy "$DEST" "$PRODUCT"
if [[ -d "$DEST" ]]; then mv "$DEST" "$STAGE/previous.app"; fi
if ! mv "$APP" "$DEST"; then
  [[ ! -d "$STAGE/previous.app" ]] || mv "$STAGE/previous.app" "$DEST"
  exit 1
fi
if [[ -n "$BACKUP" ]]; then
  stop_installed_copy "$LEGACY" PoEPriceCheck
  mv "$LEGACY" "$STAGE/legacy.app"
  echo "Archived the previous wrapper at $BACKUP"
fi
echo "Installed $DEST"

EE2="/Applications/Exiled Exchange 2.app"
if [[ ! -d "$EE2" ]]; then
  echo "Install Exiled Exchange 2 in /Applications for Control+D. Control+C works without it."
elif ! codesign --verify --deep --strict "$EE2"; then
  echo "Warning: Exiled Exchange 2 failed signature verification and may quit at startup."
  echo "See the EE2 troubleshooting steps in README.md. The installer left EE2 unchanged."
fi
