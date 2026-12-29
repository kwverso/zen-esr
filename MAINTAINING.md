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
a new major version (not 153), stop and escalate.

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
9. Open the browser and use it: load pages, open tabs and settings, play a video.
   `--version` alone does not prove that it works.
10. Update the version in `README.md`, commit, push both branches, then follow `RELEASING.md`.

## Stop and escalate to a stronger model when

- a patch does not apply, or a C++/Rust compile error appears;
- the same build fails twice;
- `release.sh --check` reports a problem you cannot explain;
- the fix would change compiler or build settings, or the look or behaviour of the UI;
- Firefox ESR moves to a new major version.

Never delete a failing patch, skip a check or publish an untested build to get past a problem.

## Known traps

- Changing build settings in an existing build folder leaves stale generated headers and
  causes misleading compile errors. Run `./mach clobber` in `engine/` first, or use a separate folder.
- A failed build can leave a binary that still runs and reports the right version.
- A root `mozconfig` file silently changes every build. It is git-ignored, so `git status`
  does not show it.
- Files in `engine/` are not committed. Export changes with `npx surfer export <path>`.
- `ZEN_RELEASE=1` replaces the compiler in `~/.mozbuild` and invalidates the build cache.
- After any change to `prefs/`, run `npm run ffprefs` and expect a near-full rebuild.
