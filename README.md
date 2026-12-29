# Zen ESR — a frozen-UI Zen Browser fork

**An unofficial, AI-maintained fork of [Zen Browser](https://github.com/zen-browser/desktop).**
The Zen front-end is frozen at **1.21.9b** (July 2026, built on Firefox 153.0).
The Firefox backend tracks **Firefox ESR 153** security releases (currently 153.9.0esr).

> Not affiliated with the Zen Browser project or Mozilla. Zen Browser and Firefox are their
> respective projects' names; the code here is MPL-2.0 (see `LICENSE`).

## Download

Linux x86_64 builds are attached to the [releases](../../releases):

| File | What it is |
| --- | --- |
| `zen-esr-1.21.9b-linux-x86_64.tar.xz` | Plain tarball. Extract anywhere and run `zen/zen`. |
| `zen-esr-1.21.9b-linux-x86_64.AppImage` | Single-file executable (`chmod +x`, run it). |
| `zen-esr-1.21.9b-side-by-side.flatpak` | Flatpak with app ID `io.github.kwverso.ZenESR` — installs alongside official Zen Browser. |
| `zen-esr-1.21.9b-replace.flatpak` | Flatpak with app ID `app.zen_browser.zen` — takes the place of the official Zen Browser Flatpak. |
| `SHA256SUMS` | Checksums for the files above. |

All 41 locales that Zen 1.21.9b ships are bundled in the build: change the UI language in
Settings → General → Language. Only Linux x86_64 is built.

### Installing the Flatpak

The **side-by-side Flatpak** is the recommended way in: it has its own app ID
(`io.github.kwverso.ZenESR`) and its own fresh profile, and sits alongside official Zen Browser
without touching it.

    flatpak install --user zen-esr-1.21.9b-side-by-side.flatpak
    flatpak run io.github.kwverso.ZenESR

#### The replace bundle (not recommended)

The replace bundle shares the official app ID (`app.zen_browser.zen`) so it can take the
official Flatpak's place. **Installing it on top of official Zen, or reusing the profile that
official Zen has already opened, is not recommended**, because this build is older than
current Zen:

- **Older browser, shared profile.** This fork is Zen 1.21.9b on Firefox ESR 153.9, while
  official Zen has moved on to newer Firefox bases (Zen 1.28b built on Firefox 162). Flatpak
  stores an app's data, including the browser profile, under `~/.var/app/app.zen_browser.zen`
  keyed by app ID, so the replace bundle uses the same profile official Zen uses.
- **Downgrade guard.** When a profile was last used by a newer Firefox, Firefox refuses to
  open it normally: it shows "You've launched an older version of Firefox" with only **Create
  New Profile** or **Quit**, and warns that using an older version can corrupt bookmarks and
  browsing history. There is a `--allow-downgrade` command-line flag; do not use it.
- **Not an in-place Flatpak override.** The replace bundle's Flatpak branch is `master`, while
  Flathub's official Zen is on `stable`, so installing the bundle does not replace the Flathub
  ref; both would be installed. Remove the official Flatpak first if you still want the replace
  bundle:

      flatpak uninstall app.zen_browser.zen
      flatpak install --user zen-esr-1.21.9b-replace.flatpak
      flatpak run app.zen_browser.zen

If you need your existing data, back up `~/.var/app/app.zen_browser.zen` first (copy it
somewhere safe) and accept the downgrade risk. Otherwise prefer the side-by-side Flatpak with
a fresh profile.

## Updates

Built-in application updates are **disabled** in every build (locked `app.update.auto=false`
plus a `distribution/policies.json` with `DisableAppUpdate`). Nothing is sent to Zen's or
Mozilla's update servers.

New builds are published as GitHub releases. To update a tarball or AppImage, download the
newer artefact and reinstall it.

### Flatpak automatic updates

Flatpak installs can update from the signed repository (GPG key published in the repo file,
hosted on GitHub Pages):

    flatpak remote-add --if-not-exists --user zen-esr https://kwverso.github.io/zen-esr-flatpak/zen-esr.flatpakrepo
    flatpak install --user zen-esr io.github.kwverso.ZenESR
    # or the replace app id:
    flatpak install --user zen-esr app.zen_browser.zen

After that, `flatpak update` (and the desktop's built-in update check) picks up new releases.
The single-file `.flatpak` bundles below are local installs and do not follow the remote;
reinstall from the remote (or a newer bundle) to update them.

Repository source: https://github.com/kwverso/zen-esr-flatpak

## Missing: Google Safe Browsing

**These builds do not include Google Safe Browsing**, so they will not warn you about known
phishing or malware sites, and downloads are not checked against Google's lists.

The service needs a Google API key built into the browser. Keys are issued to each project,
official Zen and Firefox builds use their own, and this fork does not have one. The related
switches may still appear in Settings, but they have no working Google service behind them.

Firefox's tracking protection uses separate lists from Mozilla and does not depend on this key.
If you rely on phishing and malware warnings, use a browser that includes them.

## What this is

Zen Browser ships its own patches and UI on top of Firefox. This fork keeps the "Zen part"
at 1.21.9b and only changes the engine underneath, so the interface doesn't churn while
security fixes keep landing.

- **Frozen:** `src/` — Zen's patches, front-end files, themes, shortcuts, behaviour.
- **Tracked:** the Firefox base, pinned to Firefox ESR (`surfer.json` pins the version).
- **Exception:** a Mozilla security fix can touch front-end files (e.g. PDF.js). Those get
  backported; feature/UI changes don't.

Day-to-day, the only thing allowed to change the look or behaviour is a security fix.

## How it works

Same machinery as upstream Zen: `surfer.json` pins the Firefox version, `src/` holds patches
and Zen files, and [surfer](https://github.com/zen-browser/surfer) downloads the Firefox
source into `engine/` (git-ignored) and applies the patches. `npm run init` downloads,
imports and bootstraps; `npm run build` builds.

Default preferences are generated from the YAML files in `prefs/` (`npm run ffprefs`). The
fork's update-disabling prefs live in `prefs/firefox/browser.yaml` and `prefs/zen/updates.yaml`.

## Building

Follow [Zen's build docs](https://docs.zen-browser.app/contribute/desktop/building). Requirements:
Debian 13/Ubuntu LTS, 4+ cores, 8 GB+ RAM, 30 GB+ free disk (100 GB comfortable), Node 21+,
Python 3, Rust, clang, sccache. On a 6 vCPU / 12 GB VPS the full build takes ~70 minutes; an
edit to `prefs/` recompiles most of the tree.

    npm ci
    npm run init
    npx surfer ci --brand release --display-version 1.21.9b
    npm run build -- -j 4 --skip-patch-check
    sh scripts/download-language-packs.sh
    npm run package

`scripts/download-language-packs.sh` fetches the non-English locale data and embeds it in the
multi-locale package (skip it and the build is en-US only). `surfer ci --brand release` is
required for a shippable build: without it the build reports
version 1.0.0 with the unofficial brand and `npm run package` fails. A `mach package` tarball
has no `distribution/` directory, so the release process copies
`build/AppDir/distribution/policies.json` into the staged `zen/` directory before re-tarring.

For the fork, `--disable-crashreporter` is unconditional (see `configs/common/mozconfig`);
Zen's telemetry/data-reporting defaults (off) are unchanged.

## AI maintenance

This fork is created and maintained by an AI agent: the rebases, conflict resolution, builds
and documentation are all AI-written. Expect AI-authored commits. Verify before you rely on
it.

## Branches

- `frozen-ui` — default; the frozen-UI fork.
- `esr153` — the ESR 153 rebase working branch (same tip as `frozen-ui` for now).
- Other branches mirror `zen-browser/desktop` for reference.

## License

MPL-2.0 — see `LICENSE`. Based on Zen Browser by the Zen OSS Team.
