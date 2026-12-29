#!/usr/bin/env bash
# Build all release artefacts for the Zen ESR fork on the Linux build host.
# Run AFTER `npm run build -- -j N --skip-patch-check` has succeeded.
#
# Usage: scripts/release.sh <tag> [--publish-pages]
#   tag example: v0.3.0
#   --publish-pages also updates the signed Flatpak repo and pushes it to gh-pages.
#
# Env overrides: FLATPAK_DIR (/srv/zen-flatpak), GPG_KEY, GPG_HOME, OUT_DIR,
#                APPTIMAGETOOL_DIR ($HOME/appimage-tools)
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"

TAG=${1:?usage: scripts/release.sh <tag> [--publish-pages]}
PUBLISH_PAGES=${2:-}
FLATPAK_DIR=${FLATPAK_DIR:-/srv/zen-flatpak}
GPG_KEY=${GPG_KEY:-EC648D1E2A0F41AB27CE9E27F13A5F45B1DE232B}
GPG_HOME=${GPG_HOME:-$HOME/.gnupg}
OUT_DIR=${OUT_DIR:-$HOME/release-$TAG}
APPIMAGETOOL_DIR=${APPIMAGETOOL_DIR:-$HOME/appimage-tools}

VERSION=$(python3 -c 'import json; print(json.load(open("surfer.json"))["brands"]["release"]["release"]["displayVersion"])')
BIN=engine/obj-x86_64-pc-linux-gnu/dist/bin/zen
[ -x "$BIN" ] || { echo "no built binary at $BIN - run npm run build first" >&2; exit 1; }
GOT=$("$BIN" --version)
[ "$GOT" = "Mozilla Zen $VERSION" ] || { echo "binary reports '$GOT', expected 'Mozilla Zen $VERSION' (set the release brand first)" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT_DIR"

echo "== language packs =="
sh scripts/download-language-packs.sh

echo "== package =="
npm run package

echo "== tarball + policies.json =="
tar -xJf "dist/zen-$VERSION.en-US.linux-x86_64.tar.xz" -C "$WORK"
mkdir -p "$WORK/zen/distribution"
cp build/AppDir/distribution/policies.json "$WORK/zen/distribution/policies.json"
tar -C "$WORK" -cJf "$OUT_DIR/zen-esr-$VERSION-linux-x86_64.tar.xz" zen

echo "== AppImage =="
AD=$WORK/AppDir
cp -a build/AppDir "$AD"
cp configs/branding/release/logo128.png "$AD/usr/share/icons/hicolor/128x128/apps/zen.png"
cp configs/branding/release/logo128.png "$AD/zen.png"
ln -sf zen.png "$AD/.DirIcon"
cp -a "$WORK/zen/." "$AD/"
sed -i "s/\$VERSION/$VERSION/g" "$AD/zen.desktop"
chmod +x "$AD/AppRun" "$AD/zen"
sed -i 's|URUNTIME_MOUNT=[0-9]|URUNTIME_MOUNT=0|' "$APPIMAGETOOL_DIR/uruntime-appimage-squashfs-lite-x86_64"
(cd "$APPIMAGETOOL_DIR" && \
  APPIMAGE_EXTRACT_AND_RUN=1 ./appimagetool-x86_64.AppImage "$AD" "$OUT_DIR/zen-esr-$VERSION-linux-x86_64.AppImage" \
    --runtime-file ./uruntime-appimage-squashfs-lite-x86_64)

echo "== Flatpak (signed repo) =="
cp "$OUT_DIR/zen-esr-$VERSION-linux-x86_64.tar.xz" "$FLATPAK_DIR/side/zen-esr-linux-x86_64.tar.xz"
cp "$OUT_DIR/zen-esr-$VERSION-linux-x86_64.tar.xz" "$FLATPAK_DIR/replace/zen-esr-linux-x86_64.tar.xz"
flatpak_build() {
  ( cd "$FLATPAK_DIR" && sudo flatpak-builder --disable-cache --force-clean --disable-rofiles-fuse \
    --repo="$FLATPAK_DIR/repo-updates" --gpg-sign="$GPG_KEY" --gpg-homedir="$GPG_HOME" "$1" "$2" )
}
flatpak_build "$FLATPAK_DIR/build-side" "$FLATPAK_DIR/side/io.github.kwverso.ZenESR.yml"
flatpak_build "$FLATPAK_DIR/build-replace" "$FLATPAK_DIR/replace/app.zen_browser.zen.yml"
sudo flatpak build-update-repo --gpg-sign="$GPG_KEY" --gpg-homedir="$GPG_HOME" \
  --generate-static-deltas --prune --title="Zen ESR" \
  --homepage=https://github.com/kwverso/zen-esr \
  --comment="Signed Flatpak builds of the Zen ESR fork" "$FLATPAK_DIR/repo-updates"

if [ "$PUBLISH_PAGES" = "--publish-pages" ]; then
  echo "== publish gh-pages =="
  PAGES_DIR=${PAGES_DIR:-$HOME/flatpak-pages}
  ( cd "$PAGES_DIR"
    find . -mindepth 1 -maxdepth 1 ! -name .git ! -name zen-esr.flatpakrepo -exec rm -rf {} +
    sudo tar -C "$FLATPAK_DIR/repo-updates" --exclude=.lock -cf - . | tar -xf -
    sudo chown -R "$(id -un):$(id -gn)" .
    git add -A
    git commit -q -m "tmp pre-squash"
    # single-commit snapshot: gh-pages holds one tree per release, no history bloat
    git checkout -q --orphan gh-pages-new
    git add -A
    git commit -q -m "flatpak repo: $TAG"
    git branch -M gh-pages-new gh-pages
    git push -q -f origin gh-pages )
fi

echo "== bundles + checksums =="
sudo flatpak build-bundle "$FLATPAK_DIR/repo-updates" "$OUT_DIR/zen-esr-$VERSION-side-by-side.flatpak" io.github.kwverso.ZenESR
sudo flatpak build-bundle "$FLATPAK_DIR/repo-updates" "$OUT_DIR/zen-esr-$VERSION-replace.flatpak" app.zen_browser.zen
( cd "$OUT_DIR" && sha256sum zen-esr-* > SHA256SUMS )

echo
echo "Artifacts in $OUT_DIR:"
ls -la "$OUT_DIR"
echo
echo "Next: copy $OUT_DIR to the machine with gh auth (tar over ssh), verify SHA256SUMS, then:"
echo "  gh release create $TAG --repo kwverso/zen-esr --title '...' --notes-file notes.md sha256sums-and-assets..."
