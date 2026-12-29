# Releasing a Zen ESR build

Two machines are involved:

- **build host** — the Debian VPS with `~/zen-desktop` (engine + objdir) and `/srv/zen-flatpak` (Flatpak manifests, build dirs, signed repo).
- **gateway** — has `gh` authenticated as `kwverso`; used to upload the GitHub release and to host the Flatpak Pages repo (`kwverso/zen-esr-flatpak`, `gh-pages` branch).

## Normal release (no ESR bump)

On the build host, from `~/zen-desktop`:

1. Make sure the release brand is active and the version is right:

       npx surfer ci --brand release --display-version 1.21.9b
       cat engine/browser/config/version.txt

2. Build (see `README.md`); a cold build takes ~1 h on the VPS, warm builds are faster thanks to sccache:

       npm run build -- -j 4 --skip-patch-check

3. Run `scripts/release.sh --check`. If it reports a problem, fix the cause; do not bypass it.
   Then produce every artifact and (optionally) publish the Flatpak repo:

       scripts/release.sh v0.3.0 --publish-pages

   Output goes to `~/release-v0.3.0/`: tarball (with `distribution/policies.json`), AppImage,
   both `.flatpak` bundles, `SHA256SUMS`. `--publish-pages` rebuilds the signed OSTree repo,
   pushes it to the `gh-pages` branch of `kwverso/zen-esr-flatpak` and the desktop picks it up
   on next `flatpak update` (GitHub Pages takes 1-2 min to serve the new commit).

4. Copy the artifacts to the gateway and verify checksums:

       ssh <build-host> 'tar -C ~/release-v0.3.0 -cf - .' | tar -xf -
       sha256sum -c SHA256SUMS

5. Tag the commit that was built and push the tag **first**, otherwise GitHub creates the tag
   itself on whatever the default branch points at:

       git tag -a v0.3.0 -m 'v0.3.0' && git push fork v0.3.0

6. Publish the GitHub release from the gateway:

       gh release create v0.3.0 --verify-tag --repo kwverso/zen-esr --title 'Zen ESR v0.3.0 — ...' \
         --notes-file notes.md zen-esr-*.tar.xz zen-esr-*.AppImage zen-esr-*.flatpak SHA256SUMS

## ESR bump

See `MAINTAINING.md`.

## Flatpak update repository (reference)

- GPG signing key (never commit it): fingerprint `EC648D1E2A0F41AB27CE9E27F13A5F45B1DE232B`, keyring in
  `~/.gnupg` on the build host. The public key is embedded in
  `https://kwverso.github.io/zen-esr-flatpak/zen-esr.flatpakrepo`.
- Repo source: `/srv/zen-flatpak/repo-updates`. `release.sh` builds and publishes only the
  side-by-side app (`io.github.kwverso.ZenESR`, branch `master`). The legacy
  `app.zen_browser.zen` ref shipped up to v0.3.1 is left in place untouched and is no longer
  rebuilt or bundled — do not prune or remove it.
- Pages working copy: `~/flatpak-pages` (git clone of `gh-pages`, remote
  `git@github-zenflatpak:kwverso/zen-esr-flatpak.git`).
- Flatpak recipes and metadata (ids, desktop files, metainfo) live in `build/flatpak-esr/`;
  `release.sh` copies them to the work area `/srv/zen-flatpak`, so edit them here, not there.
  If the UI version ever changes, update `metadata/version` and the metainfo `<release version>`.
- flatpak-builder caches module builds even when a local source archive changes — the script
  passes `--disable-cache`; keep that.
- `release.sh` replaces the gh-pages history with a single commit on every publish, so the
  Pages repo does not grow with each release.
