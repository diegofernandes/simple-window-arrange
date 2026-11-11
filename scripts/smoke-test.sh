#!/usr/bin/env bash
# Testes automáticos do app já montado (rode scripts/build-app.sh antes).
#
# 1. Assinatura: hardened runtime ligado e nenhum entitlement.
# 2. Injeção de código: uma biblioteca passada por DYLD_INSERT_LIBRARIES não pode ser
#    carregada pelo app. Um controle sem hardened runtime prova que o teste detecta a injeção,
#    e outro mostra se o sistema aplica o hardened runtime; se não aplica, o resultado sai
#    como inconclusivo em vez de aprovado.
# 3. Configuração (só no CI, porque mexe no config.json real do usuário): o app abre com
#    valores absurdos e guarda um arquivo ilegível em vez de sobrescrevê-lo.
#
# Não cobre o encaixe de janelas: ele depende da permissão de Acessibilidade, que só uma
# pessoa pode conceder nos Ajustes do Sistema.
set -euo pipefail

cd "$(dirname "$0")/.."
APP="build/Simple Window Arrange.app"
EXECUTABLE="SimpleWindowArrange"
WORK="$(mktemp -d)"
APP_PID=""

cleanup() {
  if [[ -n "$APP_PID" ]]; then kill "$APP_PID" 2>/dev/null || true; fi
  rm -rf "$WORK"
}
trap cleanup EXIT

fail() { echo "FALHOU: $*" >&2; exit 1; }
pass() { echo "ok: $*"; }

[[ -d "$APP" ]] || fail "app não encontrado em $APP (rode scripts/build-app.sh)"

# Abre o executável de um .app, espera e confere se continua vivo. Deixa o PID em APP_PID.
launch() {
  local app="$1"; shift
  env "$@" "$app/Contents/MacOS/$EXECUTABLE" >"$WORK/app.log" 2>&1 &
  APP_PID=$!
  sleep 4
}

stop() {
  if [[ -n "$APP_PID" ]]; then
    kill "$APP_PID" 2>/dev/null || true
    wait "$APP_PID" 2>/dev/null || true
    APP_PID=""
  fi
}

is_running() { kill -0 "$APP_PID" 2>/dev/null; }

echo "== 1. Assinatura =="
codesign --verify --strict "$APP" || fail "assinatura inválida"
SIGNATURE="$(codesign -dv "$APP" 2>&1)"
grep "flags=.*runtime" <<<"$SIGNATURE" >/dev/null || fail "hardened runtime desligado: $SIGNATURE"
pass "hardened runtime ligado"
ENTITLEMENTS="$(codesign -d --entitlements - --xml "$APP" 2>/dev/null || true)"
if grep "<key>" <<<"$ENTITLEMENTS" >/dev/null; then
  fail "o app não deveria ter entitlements: $ENTITLEMENTS"
fi
pass "nenhum entitlement"

echo "== 2. Injeção de código =="
cat >"$WORK/probe.c" <<'PROBE'
#include <stdio.h>
#include <stdlib.h>
__attribute__((constructor)) static void probe(void) {
    const char *path = getenv("SWA_PROBE_MARKER");
    if (!path) return;
    FILE *f = fopen(path, "w");
    if (f) { fputs("carregada", f); fclose(f); }
}
PROBE
clang -dynamiclib -arch arm64 -arch x86_64 "$WORK/probe.c" -o "$WORK/probe.dylib"

# Controle: a mesma cópia do app, assinada sem hardened runtime, tem que carregar a biblioteca.
CONTROL="$WORK/Controle.app"
cp -R "$APP" "$CONTROL"
codesign --force --sign - "$CONTROL"
launch "$CONTROL" DYLD_INSERT_LIBRARIES="$WORK/probe.dylib" SWA_PROBE_MARKER="$WORK/controle.txt"
stop
[[ -f "$WORK/controle.txt" ]] || fail "o controle não carregou a biblioteca; o teste de injeção não prova nada neste sistema"
pass "controle sem hardened runtime carrega a biblioteca (o teste detecta a injeção)"

# Segundo controle: quem barra a injeção é o macOS, não o app. Um programa mínimo assinado
# com hardened runtime mostra se este sistema aplica a proteção. Em máquinas com a Proteção
# da Integridade do Sistema (SIP) desligada, como algumas máquinas virtuais de CI, ele não aplica.
cat >"$WORK/hello.c" <<'HELLO'
int main(void) { return 0; }
HELLO
clang "$WORK/hello.c" -o "$WORK/hello"
codesign --force --options runtime --sign - "$WORK/hello"
DYLD_INSERT_LIBRARIES="$WORK/probe.dylib" SWA_PROBE_MARKER="$WORK/hello.txt" "$WORK/hello" || true
echo "SIP: $(csrutil status 2>&1 || true)"

launch "$APP" DYLD_INSERT_LIBRARIES="$WORK/probe.dylib" SWA_PROBE_MARKER="$WORK/app.txt"
is_running || { cat "$WORK/app.log" >&2; fail "o app fechou sozinho ao abrir"; }
stop
pass "o app abre e continua aberto"

if [[ -f "$WORK/hello.txt" ]]; then
  MESSAGE="este sistema não aplica o hardened runtime (um programa mínimo com hardened runtime também carregou a biblioteca); a proteção contra injeção não pôde ser conferida aqui"
  echo "INCONCLUSIVO: $MESSAGE"
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then echo "::warning title=Teste de injeção inconclusivo::$MESSAGE"; fi
else
  [[ ! -f "$WORK/app.txt" ]] || fail "o app carregou uma biblioteca injetada por DYLD_INSERT_LIBRARIES"
  pass "o app ignora DYLD_INSERT_LIBRARIES"
fi

echo "== 3. Configuração =="
if [[ "${CI:-}" != "true" ]]; then
  echo "pulado: só roda no CI, para não mexer no seu config.json"
  echo "Tudo certo."
  exit 0
fi

CONFIG_DIR="$HOME/Library/Application Support/SimpleWindowArrange"
CONFIG="$CONFIG_DIR/config.json"
rm -rf "$CONFIG_DIR"
mkdir -p "$CONFIG_DIR"

cat >"$CONFIG" <<'JSON'
{"layouts":[{"id":"6F1C2D7E-0000-4000-8000-000000000001","name":"Teste","zones":[
   {"id":"6F1C2D7E-0000-4000-8000-000000000002","x":5,"y":-3,"width":1e300,"height":0},
   {"id":"6F1C2D7E-0000-4000-8000-000000000003","x":0,"y":0},
   "lixo"]}],
 "gap":1e300,"dragModifier":42,"screenAssignments":{"tela":"não é uuid"}}
JSON
launch "$APP"
is_running || { cat "$WORK/app.log" >&2; fail "o app fechou sozinho com valores absurdos no config.json"; }
stop
[[ -f "$CONFIG" ]] || fail "um config.json legível não deveria ter sido movido"
pass "o app abre com valores absurdos no config.json"

printf '{ quebrado' >"$CONFIG"
launch "$APP"
is_running || { cat "$WORK/app.log" >&2; fail "o app fechou sozinho com o config.json ilegível"; }
stop
BACKUP="$(find "$CONFIG_DIR" -name 'config.invalido-*.json' | head -n 1)"
[[ -n "$BACKUP" ]] || fail "o config.json ilegível não foi guardado"
[[ "$(cat "$BACKUP")" == "{ quebrado" ]] || fail "a cópia guardada não tem o conteúdo original"
pass "o config.json ilegível foi guardado em $(basename "$BACKUP")"

echo "Tudo certo."
