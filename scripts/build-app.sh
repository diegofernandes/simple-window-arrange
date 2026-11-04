#!/usr/bin/env bash
# Compila o app e monta o pacote build/Simple Window Arrange.app
# Uso: scripts/build-app.sh            (arquitetura da máquina)
#      UNIVERSAL=1 scripts/build-app.sh (arm64 + x86_64)
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="Simple Window Arrange"
EXECUTABLE="SimpleWindowArrange"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"

if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  swift build -c release --arch arm64 --arch x86_64
  BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
else
  swift build -c release
  BIN_DIR="$(swift build -c release --show-bin-path)"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$EXECUTABLE" "$APP/Contents/MacOS/$EXECUTABLE"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Assinatura ad hoc: suficiente para rodar localmente e para a permissão de Acessibilidade.
# Para distribuir, troque "-" por uma identidade "Developer ID Application".
codesign --force --sign "${CODESIGN_IDENTITY:--}" "$APP"

echo "App gerado em: $APP"
