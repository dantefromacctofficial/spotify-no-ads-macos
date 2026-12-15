#!/usr/bin/env bash
# build.sh — build spotify-no-ads.app + dist/spotify-no-ads.dmg
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
BUILD="$HERE/build"
APP="$BUILD/spotify-no-ads.app"
DIST="$HERE/dist"
TOOL_SRC="$HERE/../spotify-no-ads"

c_ok=$'\033[32m'; c_dim=$'\033[2m'; c_0=$'\033[0m'
say() { printf "  %sOK  %s %s\n" "$c_ok" "$c_0" "$*"; }
dim() { printf "  %s%s%s\n" "$c_dim" "$*" "$c_0"; }

[[ -f "$TOOL_SRC/spotify-no-ads.sh" ]] || { echo "không thấy tool ở $TOOL_SRC"; exit 1; }

echo "== icon"
mkdir -p "$HERE/build/assets"
if [[ ! -f "$HERE/assets/AppIcon.icns" || "$HERE/assets/make_icon.swift" -nt "$HERE/assets/AppIcon.icns" ]]; then
    iconset="$HERE/build/assets/AppIcon.iconset"
    rm -rf "$iconset"; mkdir -p "$iconset"
    png="$HERE/build/assets/icon.png"
    swift "$HERE/assets/make_icon.swift" "$png" >/dev/null
    for s in 16 32 64 128 256 512; do
        sips -z $s $s "$png" --out "$iconset/icon_${s}x${s}.png" >/dev/null
        d=$((s * 2))
        sips -z $d $d "$png" --out "$iconset/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$iconset" -o "$HERE/assets/AppIcon.icns"
    rm -rf "$iconset"
    say "icon dựng xong"
else
    dim "icon có sẵn"
fi

echo "== assemble"
rm -rf "$BUILD/spotify-no-ads.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/tools"

cp "$HERE/app/Info.plist" "$APP/Contents/Info.plist"
cp "$HERE/assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp -R "$HERE/app/ui" "$APP/Contents/Resources/ui"
cp "$HERE/assets/fonts/"*.ttf "$HERE/app/ui/fonts/" && cp -R "$HERE/app/ui/fonts" "$APP/Contents/Resources/ui/fonts"

# tool: script + lib + patches + docs
cp "$TOOL_SRC/spotify-no-ads.sh" "$APP/Contents/Resources/tools/"
cp -R "$TOOL_SRC/lib" "$TOOL_SRC/patches" "$APP/Contents/Resources/tools/"
cp "$TOOL_SRC/HUONG-DAN.md" "$TOOL_SRC/BAO-MAT.md" "$APP/Contents/Resources/tools/" 2>/dev/null || true
chmod +x "$APP/Contents/Resources/tools/spotify-no-ads.sh" "$APP/Contents/Resources/tools/lib/"*.sh "$APP/Contents/Resources/tools/lib/"*.pl
say "resources xong"

echo "== compile"
swiftc -O -target "$(uname -m)-apple-macos12.0" \
    -framework Cocoa -framework WebKit \
    -o "$APP/Contents/MacOS/spotify-no-ads" "$HERE/app/main.swift"
say "swift ok ($(du -h "$APP/Contents/MacOS/spotify-no-ads" | cut -f1))"

echo "== sign"
xattr -cr "$APP"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP" >/dev/null && say "codesign ad-hoc ok"

echo "== dmg"
mkdir -p "$DIST"
rm -rf "$BUILD/dmg" && mkdir -p "$BUILD/dmg"
cp -R "$APP" "$BUILD/dmg/"
ln -s /Applications "$BUILD/dmg/Applications"
rm -f "$DIST/spotify-no-ads.dmg"
hdiutil create -volname "spotify-no-ads" -srcfolder "$BUILD/dmg" -fs HFS+ \
    -format UDZO -imagekey zlib-level=9 -ov "$DIST/spotify-no-ads.dmg" >/dev/null
say "dmg $(du -h "$DIST/spotify-no-ads.dmg" | cut -f1) → $DIST/spotify-no-ads.dmg"

echo
echo "  app: $APP"
echo "  dmg: $DIST/spotify-no-ads.dmg"
