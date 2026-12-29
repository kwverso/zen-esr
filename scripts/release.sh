#!/usr/bin/env bash
# Build all release artefacts for the Zen ESR fork on the Linux build host.
# Run AFTER `npm run build -- -j N --skip-patch-check` has succeeded.
#
# Usage: scripts/release.sh <tag> [--publish-pages]
#        scripts/release.sh --check     only run the safety checks, build nothing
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
FF_VERSION=$(python3 -c 'import json; print(json.load(open("surfer.json"))["version"]["version"])')
FF_MILESTONE=${FF_VERSION%esr}
OBJ=engine/obj-x86_64-pc-linux-gnu
BIN=$OBJ/dist/bin/zen
FLATPAK_SRC=build/flatpak-esr

# --- safety checks -------------------------------------------------------------------------
# The UI version never changes, so `zen --version` cannot reveal an outdated or half-finished
# build. These checks look at the Firefox version and at the build itself.
PROBLEMS=0
problem() { echo "  PROBLEM: $*" >&2; PROBLEMS=$((PROBLEMS + 1)); }
ini() { sed -n "s/^$2=//p" "$1" 2>/dev/null | head -1; }

echo "== safety checks (UI $VERSION, Firefox $FF_VERSION) =="
if pgrep -f 'mach build' >/dev/null; then
  problem "a build is still running"
fi
for f in mozconfig engine/mozconfig; do
  if [ -f "$f" ] && grep -qE '^[^#]*MOZ_OBJDIR=' "$f"; then
    problem "$f redirects the build folder; remove the override and rebuild"
  fi
done
GOT=$(tail -n 1 engine/config/milestone.txt 2>/dev/null || true)
[ "$GOT" = "$FF_MILESTONE" ] || problem "engine/ holds Firefox '$GOT' but surfer.json says $FF_VERSION"
if [ -x "$BIN" ]; then
  GOT=$("$BIN" --version || true)
  [ "$GOT" = "Mozilla Zen $VERSION" ] || problem "binary reports '$GOT', expected 'Mozilla Zen $VERSION' (set the release brand first)"
  GOT=$(ini "$OBJ/dist/bin/platform.ini" Milestone)
  [ "$GOT" = "$FF_MILESTONE" ] || problem "build is based on Firefox '$GOT', expected $FF_MILESTONE"
  A=$(ini "$OBJ/dist/bin/application.ini" BuildID)
  B=$(ini "$OBJ/dist/bin/platform.ini" BuildID)
  { [ -n "$A" ] && [ "$A" = "$B" ]; } || problem "build IDs differ ($A / $B): the last build did not finish; clobber and rebuild"
else
  problem "no built binary at $BIN; run npm run build first"
fi
for v in side replace; do
  GOT=$(cat "$FLATPAK_SRC/$v/metadata/version" 2>/dev/null || true)
  [ "$GOT" = "$VERSION" ] || problem "$FLATPAK_SRC/$v/metadata/version is '$GOT', expected $VERSION"
done
if [ "$PROBLEMS" -gt 0 ]; then
  echo "Refusing to package: $PROBLEMS problem(s)." >&2
  exit 1
fi
echo "all checks passed"
[ "$TAG" = "--check" ] && exit 0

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

echo "== browser test =="
# Opens the packaged browser and uses it. Do not skip: v0.1.0-v0.3.0 reported the right version
# but crashed on every web page.
python3 scripts/smoke_test.py "$OUT_DIR/zen-esr-$VERSION-linux-x86_64.tar.xz" \
  --ui-version "$VERSION" --firefox-version "$FF_VERSION" --screenshot "$HOME/smoke-$TAG.png"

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
# Recipes and metadata come from this repo; $FLATPAK_DIR is only the work area.
mkdir -p "$FLATPAK_DIR/side" "$FLATPAK_DIR/replace"
cp "$FLATPAK_SRC/side/io.github.kwverso.ZenESR.yml" "$FLATPAK_DIR/side/"
cp "$FLATPAK_SRC/replace/app.zen_browser.zen.yml" "$FLATPAK_DIR/replace/"
tar -C "$FLATPAK_SRC/side/metadata" -cf "$FLATPAK_DIR/side/side-meta.tar" .
tar -C "$FLATPAK_SRC/replace/metadata" -cf "$FLATPAK_DIR/replace/archive.tar" .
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
