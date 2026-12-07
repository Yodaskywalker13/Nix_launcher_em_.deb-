#!/usr/bin/env bash
# Localiza (ou instala) o Flatpak oficial do Flathub e escreve em
# build/flatpak-sources.env os diretorios `files/` que formam o sandbox:
#   APP_FILES     -> /app  (app io.mrarm.mcpelauncher)
#   RUNTIME_FILES -> /usr  (org.kde.Platform)
#   GL_FILES      -> /usr  (org.freedesktop.Platform.GL.default, opcional)

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_ID="${FLATPAK_APP_ID:-io.mrarm.mcpelauncher}"
OUT="$ROOT_DIR/build/flatpak-sources.env"
INSTALL_FLAGS=(--user)

# Permite override via FLATPAK_INSTALL_FLAGS (ex.: "--system" em CI com sudo).
if [ -n "${FLATPAK_INSTALL_FLAGS:-}" ]; then
    # shellcheck disable=SC2206
    INSTALL_FLAGS=($FLATPAK_INSTALL_FLAGS)
fi

if ! flatpak "${INSTALL_FLAGS[@]}" info "$APP_ID" >/dev/null 2>&1; then
    echo "Instalando o Flatpak oficial $APP_ID..." >&2
    flatpak "${INSTALL_FLAGS[@]}" install -y flathub "$APP_ID"
fi

locate() {
    flatpak "${INSTALL_FLAGS[@]}" info --show-location "$1" 2>/dev/null || true
}

APP_DIR="$(locate "$APP_ID")"
[ -n "$APP_DIR" ] || { echo "Flatpak $APP_ID nao encontrado." >&2; exit 1; }

# runtime=org.kde.Platform/x86_64/6.10 (lido do metadata do proprio app)
RUNTIME_REF="$(sed -n 's/^runtime=//p' "$APP_DIR/metadata" | head -n 1)"
RUNTIME_NAME="${RUNTIME_REF%%/*}"
RUNTIME_BRANCH="${RUNTIME_REF##*/}"
RUNTIME_DIR="$(locate "$RUNTIME_NAME//$RUNTIME_BRANCH")"

# Extensao GL usada pelo runtime (Mesa/GLVND). Nao e estritamente obrigatoria
# num .deb, mas mantem a paridade com o sandbox do Flatpak.
GL_REF="$(flatpak "${INSTALL_FLAGS[@]}" list --runtime --columns=ref 2>/dev/null \
    | grep '^org.freedesktop.Platform.GL.default/' | head -n 1 || true)"
GL_DIR=""
[ -n "$GL_REF" ] && GL_DIR="$(locate "$GL_REF")"

for d in "$APP_DIR" "$RUNTIME_DIR"; do
    [ -d "$d/files" ] || { echo "Diretorio de Flatpak invalido: $d" >&2; exit 1; }
done

mkdir -p "$(dirname "$OUT")"
{
    printf 'APP_FILES=%q\n' "$APP_DIR/files"
    printf 'RUNTIME_FILES=%q\n' "$RUNTIME_DIR/files"
    printf 'GL_FILES=%q\n' "$GL_DIR"
    printf 'FLATPAK_VERSION=%q\n' "$(LC_ALL=C flatpak "${INSTALL_FLAGS[@]}" info "$APP_ID" | awk -F': *' '/Version:/{print $2; exit}')"
} > "$OUT"

echo "Fontes Flatpak gravadas em $OUT" >&2
cat "$OUT" >&2
