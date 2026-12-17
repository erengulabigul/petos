#!/bin/bash
# petos.app paketini oluşturur.
#   ./build-app.sh            -> build/petos.app
#   ./build-app.sh --install  -> ayrıca /Applications'a kopyalar ve başlatır
#   ./build-app.sh --dist     -> paylaşmak için dist/petos.dmg ve dist/petos.zip (Apple Silicon + Intel)
#   ./build-app.sh --publish  -> --dist + GitHub'da yeni sürüm (VERSION dosyasındaki numarayla).
#                                Arkadaşların install.sh ile bu sürümü kurar / günceller.
#
# Developer ID ile imza + notarize (uyarısız paylaşım) için bir kere:
#   1) Xcode → Settings → Accounts → Manage Certificates → + → "Developer ID Application"
#   2) xcrun notarytool store-credentials petos --apple-id <apple-id> --team-id <TEAM_ID>
#      (şifre olarak appleid.apple.com'dan alınan uygulamaya özel şifre)
# Sonra --dist bunları kendisi kullanır. Profil adını NOTARY_PROFILE ile değiştirebilirsin.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="petos"
EXEC="petos"           # SwiftPM ürün adı
BUNDLE_ID="com.petos.app"
VERSION="$(tr -d '[:space:]' < VERSION)"                       # sürüm: VERSION dosyası
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"    # derleme numarası: commit sayısı
APP="build/$APP_NAME.app"

MODE="${1:-}"
DIST=""
if [ "$MODE" = "--dist" ] || [ "$MODE" = "--publish" ]; then DIST=1; fi
if [ "$MODE" = "--publish" ]; then
    if gh release view "v$VERSION" >/dev/null 2>&1; then
        echo "!! v$VERSION zaten yayınlanmış. Önce VERSION dosyasındaki numarayı artır (ör. 1.1.1)."
        exit 1
    fi
fi

echo "==> Sürüm $VERSION ($BUILD)"
echo "==> Derleniyor (release, Apple Silicon + Intel)"
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/$EXEC"

echo "==> Paket oluşturuluyor: $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"

echo "==> İkon üretiliyor"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
swiftc -O -parse-as-library -module-name petos Sources/petos/Core/Sprites.swift Sources/petos/Core/Wardrobe.swift Sources/petos/Mac/MacImage.swift tools/IconGen.swift -o "$TMP/icongen"
"$TMP/icongen" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

NOTARY_PROFILE="${NOTARY_PROFILE:-petos}"
SIGN_ID="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)"
if [ -n "$SIGN_ID" ]; then
    echo "==> İmzalanıyor: $SIGN_ID"
    codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
else
    echo "==> İmzalanıyor (ad-hoc — Developer ID sertifikası bulunamadı)"
    codesign --force --sign - "$APP"
fi

if [ -n "$DIST" ]; then
    echo "==> Paylaşım dosyaları (DMG, ZIP) hazırlanıyor"
    mkdir -p dist
    STAGE="$TMP/dmg"
    mkdir -p "$STAGE"
    ditto "$APP" "$STAGE/$APP_NAME.app"
    ln -s /Applications "$STAGE/Applications"
    cp "dist/BENI-OKU.txt" "$STAGE/BENİ OKU.txt" 2>/dev/null || true
    rm -f "dist/$APP_NAME.dmg"
    hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "dist/$APP_NAME.dmg" >/dev/null
    if [ -n "$SIGN_ID" ]; then
        codesign --force --timestamp --sign "$SIGN_ID" "dist/$APP_NAME.dmg"
        if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
            echo "==> Apple'a notarize için gönderiliyor (birkaç dakika sürebilir)"
            xcrun notarytool submit "dist/$APP_NAME.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
            xcrun stapler staple "dist/$APP_NAME.dmg"
            spctl -a -t open --context context:primary-signature -v "dist/$APP_NAME.dmg" || true
        else
            echo "!! Notarize bilgisi yok (profil: $NOTARY_PROFILE) — DMG imzalı ama notarize edilmedi"
        fi
    fi
    rm -f "dist/$APP_NAME.zip"
    ditto -c -k --keepParent "$APP" "dist/$APP_NAME.zip"     # install.sh bunu indirir
    echo "==> Hazır: dist/$APP_NAME.dmg, dist/$APP_NAME.zip"
fi

if [ "$MODE" = "--publish" ]; then
    echo "==> GitHub'da v$VERSION yayınlanıyor"
    git push origin HEAD
    gh release create "v$VERSION" "dist/$APP_NAME.zip" "dist/$APP_NAME.dmg" \
        --title "petos $VERSION" \
        --notes "**Mac:** kurmak ya da güncellemek için Terminal'e yapıştır:

\`\`\`
curl -fsSL https://raw.githubusercontent.com/erengulabigul/petos/main/install.sh | bash
\`\`\`

**Windows (deneme):** [petos-windows.zip](https://github.com/erengulabigul/petos/releases/latest/download/petos-windows.zip) indir, klasöre çıkar, petos.exe'yi aç. (Zip birkaç dakika içinde otomatik eklenir.)"
fi

if [ "$MODE" = "--install" ]; then
    echo "==> /Applications'a kuruluyor"
    pkill -x "$APP_NAME" 2>/dev/null || true
    pkill -x PetDog 2>/dev/null || true       # eski sürümler
    pkill -x Karamel 2>/dev/null || true
    sleep 0.5
    rm -rf "/Applications/PetDog.app" "/Applications/Karamel.app"
    rm -rf "/Applications/$APP_NAME.app"
    ditto "$APP" "/Applications/$APP_NAME.app"
    open "/Applications/$APP_NAME.app"
fi

echo "==> Tamam: $APP"
