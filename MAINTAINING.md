# Maintaining Zen ESR

Written for the AI agent that maintains this fork. Read this first; packaging and publishing
details are in `RELEASING.md`.

**The job:** keep the Zen 1.21.9b interface frozen and move the Firefox base to each new
Firefox ESR 153 release. Do not pull in newer Zen versions or features.

## Where things are

- `surfer.json`: pinned Firefox version. The UI version (`displayVersion`) stays `1.21.9b`.
- `src/`: Zen's patches and files. `engine/`: patched Firefox source, git-ignored, disposable.
- `configs/common/mozconfig`: build settings. `prefs/`: default preferences.
- `build/flatpak-esr/`: Flatpak recipes and metadata. `scripts/release.sh`: packaging.
- Branches `esr153` and `frozen-ui` are kept at the same commit.

## Is there an update?

Compare `FIREFOX_ESR` in https://product-details.mozilla.org/1.0/firefox_versions.json with
`version.version` in `surfer.json`. If it is a newer 153.x, follow the steps below. If it is
a new major version (not 153), stop and report it.

## ESR update steps

This sequence has not yet been run start to finish as a point update. Check each result.

1. Start clean: `git status` shows nothing, no build is running, and there is no `mozconfig`
   file in the repo root.
2. **Move the old source away:** `mv engine engine-<old version>`. This is essential. If
   `engine/` exists, `npm run download` skips the download, still reports success, and you
   would rebuild the old Firefox. Check for 40 GB of free disk first.
3. Set `version.version` and `version.candidate` in `surfer.json` to the new version.
4. `npm run download`, then check that `tail -n 1 engine/config/milestone.txt` shows it.
5. `npm run import`. It stops at the first patch that fails.
6. `npx surfer ci --brand release --display-version 1.21.9b`
7. Build detached from the SSH session, logging to a file:
   `npm run build -- -j 4 --skip-patch-check`. Expect roughly 40-70 minutes.
8. `scripts/release.sh --check` must pass.
9. Update the version in `README.md` and commit, but do not push the branches yet. The scheduled
   check reads `surfer.json` on GitHub, so pushing early would hide a release that then fails.
10. Follow `RELEASING.md` with the next patch version as the tag. `release.sh` runs
    `scripts/smoke_test.py`, which opens the browser, loads pages, uses tabs and settings, and
    plays a video. If it fails, nothing may be published.
11. After publishing, install the update from the Flatpak repo and check that it starts.
12. Only now push `esr153` and `frozen-ui`, then delete `engine-<old version>`.

## When something breaks

Fix it yourself. Work from evidence: read the first error in the log, compare the failing patch
with the new Firefox code, and make the smallest change that keeps Zen's behaviour.

- Patch does not apply: edit the file in `engine/`, then `npx surfer export <path>`. Check that
  every line the old patch added is still there or deliberately replaced.
- It applies but misbehaves: Firefox may have changed the rules around the patched code. Read
  how neighbouring upstream code is written now and match it.
- Browser test fails: treat it as a real bug. `sudo dmesg | grep segfault` gives a crash address;
  add 0x1000 to the `libxul.so[...]` offset and pass it to `llvm-symbolizer`.

**Stop after three failed attempts at the same problem**, or straight away if Firefox ESR moves
to a new major version. Leave the published release as it is, keep the logs, and report what
failed, what was tried and what you think is wrong.

Never delete a failing patch, skip or weaken a check, or publish an untested build to get past
a problem. A late update is better than a broken browser.

## Known traps

- Changing build settings in an existing build folder leaves stale generated headers and
  causes misleading compile errors. Run `./mach clobber` in `engine/` first, or use a separate folder.
- A failed build can leave a binary that still runs and reports the right version.
- A root `mozconfig` file silently changes every build. It is git-ignored, so `git status`
  does not show it.
- Files in `engine/` are not committed. Export changes with `npx surfer export <path>`.
- `ZEN_RELEASE=1` replaces the compiler in `~/.mozbuild` and invalidates the build cache.
- After any change to `prefs/`, run `npm run ffprefs` and expect a near-full rebuild.
- Fields added to `BrowsingContext.h` need `{.mCanSet = CanSet::Custom}`. Without it, ESR 153.9
  only lets the parent process set them and every web page process crashes.
- Firefox's software renderer aborts on some GPU calls (such as `color_mask`). It is used on
  machines without working GPU acceleration, including the build host, so rendering patches
  must avoid those calls when `software` is true.
