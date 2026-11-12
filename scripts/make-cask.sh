#!/usr/bin/env bash
# Gera o cask do Homebrew para um .dmg já pronto (e, se for o caso, já notarizado).
# Uso: scripts/make-cask.sh <versão> <caminho do .dmg> [signed|unsigned]
#      → build/simple-window-arrange.rb
#
# O cask aponta para o .dmg anexado à release vX.Y.Z no GitHub. Ele vai para o tap
# diegofernandes/homebrew-tap (docs/RELEASE.md). Sem assinatura da Apple, o cask explica
# como liberar o app no Gatekeeper; ele nunca remove a quarentena sozinho.
set -euo pipefail

cd "$(dirname "$0")/.."
VERSION="${1:?informe a versão}"
DMG="${2:?informe o caminho do .dmg}"
MODE="${3:-unsigned}"
REPO="${GITHUB_REPOSITORY:-diegofernandes/simple-window-arrange}"
OUT="build/simple-window-arrange.rb"

[[ -f "$DMG" ]] || { echo "dmg não encontrado: $DMG" >&2; exit 1; }
SHA256="$(shasum -a 256 "$DMG" | awk '{print $1}')"

{
  cat <<CASK
cask "simple-window-arrange" do
  version "$VERSION"
  sha256 "$SHA256"

  url "https://github.com/$REPO/releases/download/v#{version}/SimpleWindowArrange-#{version}.dmg"
  name "Simple Window Arrange"
  desc "Snap windows into zones you define, made for large monitors"
  homepage "https://github.com/$REPO"

  depends_on macos: ">= :ventura"

  app "Simple Window Arrange.app"

  zap trash: "~/Library/Application Support/SimpleWindowArrange"
CASK
  if [[ "$MODE" == "unsigned" ]]; then
    cat <<'CASK'

  caveats <<~EOS
    Esta versão ainda não é assinada pela Apple, então o macOS bloqueia a primeira abertura.
    Abra o app uma vez, depois vá em Ajustes do Sistema → Privacidade e Segurança e clique em
    "Abrir Mesmo Assim". Ou, no Terminal:
      xattr -dr com.apple.quarantine "/Applications/Simple Window Arrange.app"

    A cada atualização, o macOS pode pedir de novo a permissão de Acessibilidade. Se o encaixe
    parar de funcionar, remova e adicione o app de novo em Privacidade e Segurança → Acessibilidade.
  EOS
CASK
  fi
  echo "end"
} > "$OUT"

echo "$OUT"
