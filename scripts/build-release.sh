#!/usr/bin/env bash
#
# Build, ad-hoc sign and package JSONVault as a universal (arm64 + x86_64)
# .dmg ready to attach to a GitHub Release.
#
# No Apple Developer account is required. The app is signed ad-hoc (sign
# identity "-") so users who install it via Homebrew Cask never see the
# "damaged and can't be opened" Gatekeeper trap — `brew install` strips the
# quarantine xattr automatically.
#
# Usage:
#   scripts/build-release.sh 1.0.0
#
# Output:
#   build/JSONVault-<version>.dmg
#   build/JSONVault-<version>.dmg.sha256
#

set -euo pipefail

VERSION="${1:-${VERSION:-}}"
if [[ -z "$VERSION" ]]; then
    cat <<'USAGE'
Usage: scripts/build-release.sh <version>

Examples:
  scripts/build-release.sh 1.0.0
  scripts/build-release.sh 1.0.0-beta.1

The version is stamped into Info.plist's CFBundleShortVersionString and
CFBundleVersion and embedded into the DMG filename.
USAGE
    exit 1
fi

VERSION="${VERSION#v}"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_DIR"

SCHEME="JSONVault"
APP_NAME="JSONVault.app"
INFO_PLIST="JSONVault/Resources/Info.plist"

BUILD_DIR="${PROJECT_DIR}/build"
ARCHIVE_PATH="${BUILD_DIR}/JSONVault.xcarchive"
EXPORT_DIR="${BUILD_DIR}/Export"
DMG_STAGING="${BUILD_DIR}/dmg-staging"
DMG_PATH="${BUILD_DIR}/JSONVault-${VERSION}.dmg"

ORIGINAL_PLIST_BACKUP="$(mktemp)"

restore_plist() {
    if [[ -s "$ORIGINAL_PLIST_BACKUP" ]]; then
        cp "$ORIGINAL_PLIST_BACKUP" "$INFO_PLIST"
    fi
    rm -f "$ORIGINAL_PLIST_BACKUP"
}
trap restore_plist EXIT

echo "==> Cleaning build directory"
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "==> Backing up Info.plist"
cp "$INFO_PLIST" "$ORIGINAL_PLIST_BACKUP"

echo "==> Stamping version $VERSION into Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$INFO_PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $VERSION" "$INFO_PLIST"

echo "==> Archiving JSONVault as universal (arm64 + x86_64)"
xcodebuild archive \
    -project JSONVault.xcodeproj \
    -scheme "$SCHEME" \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    -destination 'generic/platform=macOS' \
    ARCHS="arm64 x86_64" \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO \
    ENABLE_HARDENED_RUNTIME=NO \
    | xcpretty 2>/dev/null || true

if [[ ! -d "$ARCHIVE_PATH/Products/Applications/$APP_NAME" ]]; then
    echo "ERROR: archive did not produce $APP_NAME — re-run without xcpretty to see the failure:"
    echo "  xcodebuild archive -scheme $SCHEME -configuration Release -archivePath $ARCHIVE_PATH ..."
    exit 1
fi

echo "==> Exporting .app"
mkdir -p "$EXPORT_DIR"
cp -R "$ARCHIVE_PATH/Products/Applications/$APP_NAME" "$EXPORT_DIR/"

echo "==> Verifying universal binary"
EXECUTABLE="$EXPORT_DIR/$APP_NAME/Contents/MacOS/JSONVault"
lipo -info "$EXECUTABLE"

echo "==> Ad-hoc codesigning (sign identity = -, no Apple cert required)"
codesign --force --deep --sign - --timestamp=none "$EXPORT_DIR/$APP_NAME"
codesign --verify --verbose "$EXPORT_DIR/$APP_NAME"

echo "==> Staging DMG contents"
rm -rf "$DMG_STAGING"
mkdir -p "$DMG_STAGING"
cp -R "$EXPORT_DIR/$APP_NAME" "$DMG_STAGING/"
# Applications symlink is injected by create-dmg via --app-drop-link; no manual ln needed.

echo "==> Building DMG"
if ! command -v create-dmg >/dev/null 2>&1; then
    echo "ERROR: create-dmg not found. Install it with: brew install create-dmg"
    exit 1
fi

DMG_BACKGROUND="$SCRIPT_DIR/assets/dmg-background.jpg"
if [[ ! -f "$DMG_BACKGROUND" ]]; then
    echo "ERROR: Background image not found at $DMG_BACKGROUND"
    exit 1
fi

create-dmg \
    --volname "JSONVault $VERSION" \
    --background "$DMG_BACKGROUND" \
    --window-pos 200 120 \
    --window-size 1000 660 \
    --icon-size 160 \
    --icon "$APP_NAME" 280 430 \
    --hide-extension "$APP_NAME" \
    --app-drop-link 720 430 \
    --no-internet-enable \
    "$DMG_PATH" \
    "$DMG_STAGING" \
    >/dev/null

echo "==> Hiding icon labels"
WRITABLE_DMG="${BUILD_DIR}/JSONVault-${VERSION}-rw.dmg"
MOUNT_POINT="/tmp/jv-mount-$$"
mkdir -p "$MOUNT_POINT"
hdiutil convert "$DMG_PATH" -format UDRW -o "$WRITABLE_DMG" -quiet
hdiutil attach -readwrite -noverify -noautoopen "$WRITABLE_DMG" \
    -mountpoint "$MOUNT_POINT" -quiet

# Patch DS_Store: zero out textSize in the icvp blob so Finder renders no labels.
# Surgical byte-level edit — only the float bytes are touched; the rest of the
# binary plist (including backgroundImageAlias) is left byte-for-byte identical.
python3 - "$MOUNT_POINT/.DS_Store" << 'PYEOF'
import sys, struct, plistlib

path = sys.argv[1]
with open(path, 'rb') as f:
    raw = bytearray(f.read())

MARKER = b'icvpblob'
patched = 0
offset = 0
while True:
    idx = raw.find(MARKER, offset)
    if idx == -1:
        break
    len_off  = idx + 8
    blob_len = struct.unpack('>I', raw[len_off:len_off+4])[0]
    data_off = len_off + 4
    blob     = bytes(raw[data_off:data_off + blob_len])
    try:
        pl        = plistlib.loads(blob)
        cur_size  = pl.get('textSize')
    except Exception:
        cur_size  = None
    if cur_size is not None and cur_size != 0.0:
        # Locate the float bytes in the bplist blob and zero them in-place.
        # Binary plist encodes reals as: 0x22 + 4-byte BE float32
        #                             or 0x23 + 8-byte BE float64
        old32 = b'\x22' + struct.pack('>f', float(cur_size))
        old64 = b'\x23' + struct.pack('>d', float(cur_size))
        new32 = b'\x22' + b'\x00' * 4
        new64 = b'\x23' + b'\x00' * 8
        replaced = False
        for old, new in ((old32, new32), (old64, new64)):
            fi = blob.find(old)
            if fi != -1:
                abs_fi = data_off + fi
                raw[abs_fi:abs_fi + len(old)] = new
                replaced = True
                patched += 1
                break
        if not replaced:
            print(f"  textSize={cur_size} found in plist but float bytes not located", file=sys.stderr)
    offset = idx + 1

with open(path, 'wb') as f:
    f.write(raw)
print(f"DS_Store patched ({patched} icvp block(s) → textSize=0)")
PYEOF

sleep 1
sync
hdiutil detach "$MOUNT_POINT" -quiet -force 2>/dev/null || true
rmdir "$MOUNT_POINT" 2>/dev/null || true
rm -f "$DMG_PATH"
hdiutil convert "$WRITABLE_DMG" -format UDZO -imagekey zlib-level=9 \
    -o "$DMG_PATH" -quiet
rm -f "$WRITABLE_DMG"

echo "==> Computing SHA256"
SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
echo "$SHA256  $(basename "$DMG_PATH")" > "${DMG_PATH}.sha256"

SIZE_HUMAN="$(du -h "$DMG_PATH" | awk '{print $1}')"

cat <<SUMMARY

====================================================
 ✅ Build complete
----------------------------------------------------
 DMG:     $DMG_PATH
 Size:    $SIZE_HUMAN
 Version: $VERSION
 SHA256:  $SHA256
====================================================

Next steps:

 1) Tag and push (if you haven't already):
      git tag v$VERSION
      git push origin v$VERSION

 2) Create the GitHub Release attaching the DMG:
      gh release create v$VERSION "$DMG_PATH" \\
        --title "JSONVault $VERSION" \\
        --generate-notes

 3) Update homebrew-tap/Casks/jsonvault.rb with:
      version "$VERSION"
      sha256 "$SHA256"

SUMMARY
