#!/usr/bin/env bash
# Compila o app e monta o pacote build/Simple Window Arrange.app
# Uso: scripts/build-app.sh            (arquitetura da máquina)
#      UNIVERSAL=1 scripts/build-app.sh (arm64 + x86_64)
# Variáveis opcionais: CODESIGN_IDENTITY, APP_VERSION (ex.: 1.0.0), APP_BUILD (ex.: 42)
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

# Ícone: os PNGs de Resources/AppIcon.iconset viram o AppIcon.icns (CFBundleIconFile no Info.plist).
iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

# Versão e número de build opcionais (o workflow de release os tira da tag).
if [[ -n "${APP_VERSION:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$APP/Contents/Info.plist"
fi
if [[ -n "${APP_BUILD:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $APP_BUILD" "$APP/Contents/Info.plist"
fi

# Hardened runtime (--options runtime) sempre ligado e nenhum entitlement: impede que outro
# processo carregue código dentro do app (DYLD_INSERT_LIBRARIES) e herde a permissão de
# Acessibilidade. Não adicione entitlements de exceção sem revisão de segurança.
#
# Sem CODESIGN_IDENTITY a assinatura é ad hoc: suficiente para rodar localmente.
# Para distribuir, defina CODESIGN_IDENTITY="Developer ID Application: Nome (TEAMID)";
# nesse caso a assinatura leva carimbo de tempo, exigido pela notarização.
IDENTITY="${CODESIGN_IDENTITY:--}"
if [[ "$IDENTITY" == "-" ]]; then
  TIMESTAMP="--timestamp=none"
else
  TIMESTAMP="--timestamp"
fi
codesign --force --options runtime "$TIMESTAMP" --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"

echo "App gerado em: $APP"
