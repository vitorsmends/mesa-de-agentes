#!/bin/bash
set -euo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
resources="$(cd "$(dirname "$0")" && pwd)"
dest="$HOME/Applications/Mesa de Agentes.app"
desktop="$HOME/Desktop/Mesa de Agentes.app"
log="$HOME/Library/Logs/Mesa de Agentes - Instalacao.log"
mkdir -p "$(dirname "$log")"
exec 3>&1
exec >>"$log" 2>&1

stage() { printf 'MESA_STAGE\t%s\t%s\n' "$1" "$2" >&3; }
trap 'printf "Falha na linha %s do instalador.\n" "$LINENO" >&2' ERR
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

install_cli() {
    local cli="$1" url="$2" interpreter="$3"
    shift 3
    if ! command -v "$cli" >/dev/null; then
        /usr/bin/curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' "$url" -o "$work/$cli.sh"
        "$interpreter" "$work/$cli.sh" "$@"
        command -v "$cli" >/dev/null
    fi
}
stage 1 "Verificando e instalando o Codex…"
install_cli codex https://chatgpt.com/codex/install.sh /bin/sh
stage 2 "Verificando e instalando o Antigravity…"
mkdir -p "$HOME/.local/bin"
install_cli agy https://antigravity.google/cli/install.sh /bin/bash --dir "$HOME/.local/bin"

stage 3 "Copiando a Mesa de Agentes para Aplicativos…"
mkdir -p "$HOME/Applications" "$HOME/Desktop"
/usr/bin/ditto "$resources/Mesa de Agentes.app" "$dest"
stage 4 "Criando os atalhos na Mesa e no Dock…"
if [[ ! -e "$desktop" && ! -L "$desktop" ]]; then
    /bin/ln -s "$dest" "$desktop"
fi
# Preserve the existing Dock entries and avoid creating a duplicate on reinstall.
if ! /usr/bin/defaults read com.apple.dock persistent-apps 2>/dev/null | /usr/bin/grep -F 'br.local.mesa-agentes' >/dev/null; then
    tile="$work/tile.plist"
    /usr/bin/plutil -create xml1 "$tile"
    /usr/bin/plutil -insert tile-type -string file-tile "$tile"
    /usr/bin/plutil -insert tile-data -dictionary "$tile"
    /usr/bin/plutil -insert tile-data.bundle-identifier -string br.local.mesa-agentes "$tile"
    /usr/bin/plutil -insert tile-data.file-label -string 'Mesa de Agentes' "$tile"
    /usr/bin/plutil -insert tile-data.file-data -dictionary "$tile"
    /usr/bin/plutil -insert tile-data.file-data._CFURLString -string "$dest" "$tile"
    /usr/bin/plutil -insert tile-data.file-data._CFURLStringType -integer 0 "$tile"
    /usr/bin/defaults write com.apple.dock persistent-apps -array-add "$(/bin/cat "$tile")"
    /usr/bin/killall Dock 2>/dev/null || true
fi

for cli in codex agy; do
    if [[ "$cli" == codex ]]; then
        if codex login status; then continue; fi
        name="ChatGPT"
    else
        if agy login --status; then continue; fi
        name="Google"
    fi
    stage 5 "Aguardando login em $name. Conclua a etapa no navegador."
    if ! "$cli" login </dev/null; then printf 'MESA_LOGIN_PENDING\n' >&3; fi
done
stage 6 "Instalação concluída."
