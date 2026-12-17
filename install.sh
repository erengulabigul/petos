#!/bin/bash
# petos kurulum ve güncelleme
#
#   curl -fsSL https://raw.githubusercontent.com/erengulabigul/petos/main/install.sh | bash
#
# "command not found: curl" hatası çıkarsa (kopyalanan satırda görünmez karakter ya da bozuk PATH):
#   /usr/bin/curl -fsSL https://raw.githubusercontent.com/erengulabigul/petos/main/install.sh | /bin/bash
#
# En son sürümü indirir, açıksa eski sürümü kapatır, Uygulamalar klasörüne kurar ve başlatır.
# Ayarlar ve Karamel'in durumu korunur. Terminal'den indirildiği için macOS'un
# "geliştirici doğrulanamadı" uyarısı çıkmaz.
set -euo pipefail
# Terminal ayarlarında PATH bozulmuş olsa da sistem araçları bulunsun
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

URL="https://github.com/erengulabigul/petos/releases/latest/download/petos.zip"
DEST="/Applications/petos.app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "🐶 petos indiriliyor..."
curl -fL --progress-bar "$URL" -o "$TMP/petos.zip"
ditto -x -k "$TMP/petos.zip" "$TMP"
if [ ! -d "$TMP/petos.app" ]; then
    echo "İndirilen dosya bozuk görünüyor. Biraz sonra tekrar dene."
    exit 1
fi

if pgrep -x petos >/dev/null; then
    echo "Açık olan petos kapatılıyor..."
    osascript -e 'quit app "petos"' >/dev/null 2>&1 || true
    for _ in 1 2 3 4 5 6; do pgrep -x petos >/dev/null || break; sleep 0.5; done
    pkill -x petos 2>/dev/null || true
fi

SUDO=""
if [ ! -w /Applications ]; then
    SUDO="sudo"
    echo "Uygulamalar klasörüne yazmak için Mac şifren istenecek."
fi
$SUDO rm -rf "$DEST"
$SUDO ditto "$TMP/petos.app" "$DEST"
$SUDO xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

open "$DEST"
VERSION="$(defaults read "$DEST/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo "")"
echo "✅ petos $VERSION kuruldu. Menü çubuğundaki 🐶 simgesine bak."
