#!/usr/bin/env bash
# Monta o .dmg de distribuição a partir do app já montado (rode scripts/build-app.sh antes).
# Uso: scripts/make-dmg.sh <versão>   →   build/SimpleWindowArrange-<versão>.dmg
#
# O .dmg traz o app e um atalho para /Applications. Não assina nem notariza: com a conta
# Apple, o workflow de release faz isso depois (docs/RELEASE.md).
set -euo pipefail

cd "$(dirname "$0")/.."
VERSION="${1:?informe a versão, ex.: scripts/make-dmg.sh 1.0.0}"
APP_NAME="Simple Window Arrange"
APP="build/$APP_NAME.app"
DMG="build/SimpleWindowArrange-$VERSION.dmg"

[[ -d "$APP" ]] || { echo "app não encontrado em $APP (rode scripts/build-app.sh)" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null

echo "$DMG"
