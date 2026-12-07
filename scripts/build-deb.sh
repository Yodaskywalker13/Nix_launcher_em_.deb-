#!/usr/bin/env bash
# Gera nixlauncher_<versao>_<arch>.deb a partir do Flatpak OFICIAL do Flathub.
#
# O sandbox do Flatpak e reproduzido em /opt/nixlauncher:
#   app/  <- files/ do app io.mrarm.mcpelauncher   (montado em /app)
#   usr/  <- files/ do runtime org.kde.Platform    (montado em /usr)
#            + extensao org.freedesktop.Platform.GL.default
#
# Uso: ./scripts/build-deb.sh
# Variaveis: FLATPAK_APP_ID, FLATPAK_INSTALL_FLAGS, ARCH.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="$(dpkg-parsechangelog -l debian/changelog -S Version)"
ARCH="${ARCH:-amd64}"
PKG="nixlauncher"
STAGE="$ROOT_DIR/build/${PKG}_${VERSION}_${ARCH}"
OUT_DIR="$ROOT_DIR/dist"
DEB="$OUT_DIR/${PKG}_${VERSION}_${ARCH}.deb"
SOURCES="$ROOT_DIR/build/flatpak-sources.env"

echo "Obtendo as fontes do Flatpak oficial..."
"$ROOT_DIR/scripts/fetch-flatpak.sh"
# shellcheck disable=SC1090
source "$SOURCES"

[ -d "$APP_FILES/bin" ] || { echo "APP_FILES invalido: $APP_FILES" >&2; exit 1; }
[ -d "$RUNTIME_FILES/lib" ] || { echo "RUNTIME_FILES invalido: $RUNTIME_FILES" >&2; exit 1; }

echo "App:     $APP_FILES"
echo "Runtime: $RUNTIME_FILES"
[ -n "${GL_FILES:-}" ] && echo "GL:      $GL_FILES"
echo "Versao:  $VERSION ($ARCH)"

# Arvore limpa.
rm -rf "$STAGE"
mkdir -p "$STAGE/DEBIAN" \
         "$STAGE/opt/nixlauncher/app" \
         "$STAGE/opt/nixlauncher/usr" \
         "$STAGE/usr/bin" \
         "$STAGE/usr/share/applications" \
         "$STAGE/usr/share/icons/hicolor/scalable/apps" \
         "$STAGE/usr/share/doc/$PKG" \
         "$OUT_DIR"

# Ordem importa: runtime -> extensao GL -> app (overlay como no Flatpak).
cp -a "$RUNTIME_FILES/." "$STAGE/opt/nixlauncher/usr/"
if [ -n "${GL_FILES:-}" ] && [ -d "$GL_FILES" ]; then
    cp -a "$GL_FILES/." "$STAGE/opt/nixlauncher/usr/"
fi
cp -a "$APP_FILES/." "$STAGE/opt/nixlauncher/app/"

# Marcadores internos do Flatpak nao sao uteis na instalacao via dpkg.
rm -f "$STAGE/opt/nixlauncher/app/.ref" "$STAGE/opt/nixlauncher/usr/.ref"

# Os binarios do Flatpak foram linkados contra o loader do proprio runtime.
# Sem isso, o loader do sistema carrega a libc do runtime (via LD_LIBRARY_PATH)
# e o processo morre com SIGSEGV. Ajustamos interpreter + RPATH dos
# executaveis para os caminhos finais da instalacao em /opt/nixlauncher.
echo "Ajustando o loader dos executaveis (patchelf)..."
command -v patchelf >/dev/null || { echo "patchelf nao encontrado" >&2; exit 1; }
LOADER=/opt/nixlauncher/usr/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2
RPATH=/opt/nixlauncher/app/lib:/opt/nixlauncher/usr/lib:/opt/nixlauncher/usr/lib/x86_64-linux-gnu
[ -e "$STAGE$LOADER" ] || { echo "loader do runtime nao encontrado: $LOADER" >&2; exit 1; }
PATCHED=0
while IFS= read -r -d '' bin; do
    magic=""
    IFS= read -r -N 4 magic < "$bin" 2>/dev/null || true
    [ "$magic" = $'\x7fELF' ] || continue
    case "$(file -b "$bin")" in
        ELF\ 64-bit*executable*x86-64*)
            if patchelf --set-interpreter "$LOADER" --force-rpath --set-rpath "$RPATH" "$bin"; then
                PATCHED=$((PATCHED + 1))
            fi
            ;;
    esac
done < <(find "$STAGE/opt/nixlauncher" -type f -print0)
echo "  $PATCHED executaveis ajustados"

# Integracao com o sistema, a partir dos arquivos oficiais do Flatpak.
install -Dm755 "src/$PKG"                    "$STAGE/usr/bin/$PKG"

DESKTOP_SRC="$APP_FILES/share/applications/io.mrarm.mcpelauncher.desktop"
if [ -f "$DESKTOP_SRC" ]; then
    sed -e 's|^Exec=.*|Exec=nixlauncher %U|' \
        -e 's|^Icon=.*|Icon=nixlauncher|' \
        "$DESKTOP_SRC" > "$STAGE/usr/share/applications/$PKG.desktop"
else
    install -Dm644 "src/$PKG.desktop" "$STAGE/usr/share/applications/$PKG.desktop"
fi

ICON_SRC="$APP_FILES/share/icons/hicolor/scalable/apps/io.mrarm.mcpelauncher.svg"
[ -f "$ICON_SRC" ] || ICON_SRC="src/$PKG.svg"
install -Dm644 "$ICON_SRC" "$STAGE/usr/share/icons/hicolor/scalable/apps/$PKG.svg"

install -Dm644 debian/copyright              "$STAGE/usr/share/doc/$PKG/copyright"
gzip -9c debian/changelog > "$STAGE/usr/share/doc/$PKG/changelog.Debian.gz"

chmod 644 "$STAGE/usr/share/applications/$PKG.desktop" \
          "$STAGE/usr/share/icons/hicolor/scalable/apps/$PKG.svg" \
          "$STAGE/usr/share/doc/$PKG/copyright" \
          "$STAGE/usr/share/doc/$PKG/changelog.Debian.gz"

INSTALLED_SIZE="$(du -sk "$STAGE" | cut -f1)"
sed -e "s/@VERSION@/$VERSION/" \
    -e "s/@ARCH@/$ARCH/" \
    -e "s/@INSTALLED_SIZE@/$INSTALLED_SIZE/" \
    scripts/control.in > "$STAGE/DEBIAN/control"

(
    cd "$STAGE"
    find . -type f ! -path './DEBIAN/*' -print0 \
        | sort -z \
        | xargs -0 -r md5sum > DEBIAN/md5sums
)

dpkg-deb --root-owner-group --build "$STAGE" "$DEB"

echo
echo "Pacote gerado: $DEB"
dpkg-deb --info "$DEB" | sed -n '1,14p'
