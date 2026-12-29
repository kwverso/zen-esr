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

3. Produce every artifact and (optionally) publish the Flatpak repo:

       scripts/release.sh v0.3.0 --publish-pages

   Output goes to `~/release-v0.3.0/`: tarball (with `distribution/policies.json`), AppImage,
   both `.flatpak` bundles, `SHA256SUMS`. `--publish-pages` rebuilds the signed OSTree repo,
   pushes it to the `gh-pages` branch of `kwverso/zen-esr-flatpak` and the desktop picks it up
   on next `flatpak update` (GitHub Pages takes 1-2 min to serve the new commit).

4. Copy the artifacts to the gateway and verify checksums:

       ssh -i ~/.ssh/id_ed25519 debian@148.113.61.131 'tar -C ~/release-v0.3.0 -cf - .' | tar -xf -

5. Publish the GitHub release (notes first, then assets):

       gh release create v0.3.0 --repo kwverso/zen-esr --title 'Zen ESR v0.3.0 — ...' \
         --notes-file notes.md zen-esr-*.tar.xz zen-esr-*.AppImage zen-esr-*.flatpak SHA256SUMS

   Then tag the same commit in the repo: `git tag -a v0.3.0 -m ... && git push fork v0.3.0`.

## ESR bump (e.g. 153.9.0esr → 153.10.0esr)

1. Edit `surfer.json` (`version.version`, `version.candidate`), run `npm run download` to fetch
   the new source, then `npm run import` to re-apply the patch set in `src/`.
2. If patches fail: fix the files in `engine/`, then export each changed file back into `src/`
   with `npx surfer export <path-inside-engine>`, rebuild and re-check.
3. If any `prefs/` YAML changed: `npm run ffprefs` (expect a near-full rebuild).
4. `npm run build -- -j 4 --skip-patch-check`, then the normal release steps above.

## Flatpak update repository (reference)

- GPG signing key: fingerprint `EC648D1E2A0F41AB27CE9E27F13A5F45B1DE232B`, keyring in
  `/home/debian/.gnupg` on the build host. The public key is embedded in
  `https://kwverso.github.io/zen-esr-flatpak/zen-esr.flatpakrepo`.
- Repo source: `/srv/zen-flatpak/repo-updates` (both apps: `io.github.kwverso.ZenESR` and
  `app.zen_browser.zen`, branch `master`).
- Pages working copy: `~/flatpak-pages` (git clone of `gh-pages`, remote
  `git@github-zenflatpak:kwverso/zen-esr-flatpak.git`).
- Flatpak metadata (ids, desktop files, metainfo version) lives in `/srv/zen-flatpak/side/side-meta.tar`
  and `/srv/zen-flatpak/replace/archive.tar`; bump `<release version>` there and the `version`
  file when the UI version changes, or `flatpak info` will show the old version.
- flatpak-builder caches module builds even when a local source archive changes — the script
  passes `--disable-cache`; keep that.
- Keep the gh-pages history bounded: each release adds ~170 MB of ostree objects. If Pages
  gets near 1 GB, replace the branch with a fresh orphan commit (the repo is rebuilt from
  `/srv/zen-flatpak/repo-updates` anyway).
