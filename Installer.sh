#!/bin/bash
set -euo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
resources="$(cd "$(dirname "$0")" && pwd)"
dest="$HOME/Applications/Mesa de Agentes.app"
desktop="$HOME/Desktop/Mesa de Agentes.app"
log="$HOME/Library/Logs/Mesa de Agentes - Instalacao.log"
mkdir -p "$(dirname "$log")"
exec >>"$log" 2>&1

dialog() {
    /usr/bin/osascript - "$1" <<'APPLESCRIPT'
on run argv
    display dialog (item 1 of argv) with title "Mesa de Agentes" buttons {"OK"} default button "OK"
end run
APPLESCRIPT
}
failed() {
    local status="$?"
    dialog "A instalação não terminou. Veja o registro em Biblioteca/Logs/Mesa de Agentes - Instalacao.log e abra o instalador novamente."
    exit "$status"
}
if ! /usr/bin/osascript <<'APPLESCRIPT'
display dialog "Instalar a Mesa de Agentes e adicionar atalhos na Mesa e no Dock? O instalador baixa as CLIs oficiais do Codex e do Antigravity quando necessário. Os dois agentes executam com permissão total." with title "Instalar Mesa de Agentes" buttons {"Cancelar", "Instalar"} default button "Instalar" cancel button "Cancelar"
APPLESCRIPT
then exit 0; fi
trap failed ERR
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
install_cli codex https://chatgpt.com/codex/install.sh /bin/sh
install_cli agy https://antigravity.google/cli/install.sh /bin/bash --skip-path --skip-aliases

mkdir -p "$HOME/Applications" "$HOME/Desktop"
/usr/bin/ditto "$resources/Mesa de Agentes.app" "$dest"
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
    dialog "Na próxima etapa, entre na sua conta $name pelo navegador. A Mesa de Agentes será aberta depois da configuração."
    "$cli" login </dev/null || true
done
/usr/bin/open -a "$dest"
