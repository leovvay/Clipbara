# LOCAL PATCH: leovvay's build of Clipbara

This is not an official Clipbara release. It is upstream Clipbara
([mobrava/Clipbara](https://github.com/mobrava/Clipbara)) with a set of
memory and speed fixes, built for one Mac. The About tab says
"Local build" under the version number.

## Branches

| Branch | Based on | What it holds |
|---|---|---|
| `perf/memory-and-speed` | `upstream/main` | The fixes, one per commit, written to be merged upstream |
| `local/leovvay` | `perf/memory-and-speed` | The same code plus the commits marked `LOCAL:` (this file, the build script, the build marker, update checks off) |

Remotes in this clone: `origin` is `leovvay/Clipbara`, `upstream` is
`mobrava/Clipbara`.

## What is patched

Each fix is one commit on `perf/memory-and-speed`; the commit messages say
what was wrong, how it was measured and what changed.

1. Stop refreshing an unused list of the newest clips.
2. Drop the history panel's unused query of every clip.
3. Fetch only the five clips the menu bar menu shows.
4. Draw the checkerboard behind image cards without a SwiftUI `Canvas`
   (each redraw took about 190 MB of GPU buffers, even with the panel hidden).
5. Make image thumbnails with ImageIO (same 640 px size as before).
6. Count decoded bytes in the thumbnail cache and decode at card size.
7. Hash and scale copied images off the main thread.
8. Show an image card's size without loading the image (sizes are kept in
   `ImageSizes.plist` next to the store, not in the database).
9. Count and look up clips in the store from the navigation bar.
10. Load the history row a page at a time and filter it in the store.
11. Keep the PNG when an image is offered as both TIFF and PNG.
12. Index clips by copy date and content hash (plain SQLite indexes, added
    before the store opens).

Measured on synthetic histories (see `PR-DRAFT.md` in the work folder for the
full table): idle memory at 10,000 clips went from 208-314 MB to about 35 MB,
and one text copy from about 1.3 s of main-thread time to about 30 ms.

## Local-only changes (`LOCAL:` commits)

- `Clipbara/Info.plist`: `SUEnableAutomaticChecks` is `false`, so Sparkle
  does not replace this build on its own. "Check for Updates…" in the menu and
  in Settings > About still works, and installing an update from there is the
  way back to the official build.
- `Clipbara/Info.plist`: a `ClipbaraLocalBuild` string, shown by
  `AboutTab` under the version. `CFBundleShortVersionString` and
  `CFBundleVersion` are untouched: Sparkle compares the build number, and
  the review prompt reads the short version.
- `scripts/build-local.sh`: builds the app without making a DMG.
- This file.

Nothing from the fix list is local-only: every fix is on the upstream branch.

The bundle identifier (`com.minsang.PasteClip`), the store location
(`~/Library/Application Support/com.minsang.PasteClip/`) and the preferences
domain are the same as upstream, so history and settings carry over in both
directions.

## Build

```sh
git switch local/leovvay
bash scripts/build-local.sh            # → build/local/Clipbara.app
```

It runs `xcodegen`, archives the `Clipbara` scheme in Release, and signs it the
way `scripts/build-release.sh` signs the DMG app: ad-hoc, Sparkle's XPC
services, Autoupdate and Updater.app first, then the framework, then the app
with the identifier-based designated requirement and
`Clipbara-Distribution.entitlements` (no App Sandbox, as shipped). It does not
make a DMG, touch `appcast.xml` or install anything.

Do not run the build-and-relaunch steps from the repository's `CLAUDE.md`
with this branch unless you mean to: the Debug build has the real bundle
identifier and opens the real history.

## Install

1. Quit Clipbara (menu bar icon > Quit Clipbara).
2. Keep the official app for going back, as a zip (an unzipped second copy
   would share the bundle id and the `clipbara://` scheme, and macOS could
   launch it instead, with automatic updates on):
   `ditto -c -k --keepParent /Applications/Clipbara.app ~/Clipbara-official-1.5.6.zip`
3. Replace it: `rm -rf /Applications/Clipbara.app && ditto build/local/Clipbara.app /Applications/Clipbara.app`
4. `xattr -cr /Applications/Clipbara.app`, then open it.
5. If pasting into the active app stops working, turn Clipbara off and on
   again in System Settings > Privacy & Security > Accessibility.

On first launch the build adds two indexes to the history database (about
0.15 s at 10,000 clips; the launch backup is taken before that) and starts
`ImageSizes.plist` next to it.

Check once that no stored preference overrides the update setting:

```sh
defaults read com.minsang.PasteClip SUEnableAutomaticChecks
```

"does not exist" is what you want. If it prints `1`, Sparkle checks
automatically despite the Info.plist; `defaults write com.minsang.PasteClip
SUEnableAutomaticChecks -bool false` turns it off (and `defaults delete
com.minsang.PasteClip SUEnableAutomaticChecks` undoes that).

## Move to a new upstream release

```sh
git fetch upstream --tags
old=$(git rev-parse perf/memory-and-speed)    # remember where the fixes were
git switch perf/memory-and-speed
git rebase v1.5.7                  # the new tag; commits upstream merged drop out
git rebase --onto perf/memory-and-speed "$old" local/leovvay   # only the LOCAL: commits move
git push --force-with-lease origin perf/memory-and-speed local/leovvay
bash scripts/build-local.sh
```

The `--onto` form matters: a plain `git rebase perf/memory-and-speed` on
`local/leovvay` would replay the old copies of the fixes on top of the new
ones whenever one of them needed a conflict fix.

If a commit conflicts, keep upstream's version of the surrounding code and
reapply the fix; the commit message says what the fix is for. If upstream has
merged all of the fixes, go back to the official build instead.

## Go back to the official build

Any of these works; history and settings stay:

- "Check for Updates…" once a release newer than 1.5.6 is out.
- Unzip `~/Clipbara-official-1.5.6.zip` and put that `Clipbara.app` in
  `/Applications` (after quitting Clipbara and removing the patched app).
- The DMG from https://github.com/mobrava/Clipbara/releases, or
  `brew reinstall --cask mobrava/tap/clipbara` if it came from Homebrew.

The official build opens the same store: the schema is unchanged, it ignores
the two extra SQLite indexes, and it never reads `ImageSizes.plist` (safe to
delete). Automatic update checks come back on with the official Info.plist,
unless you wrote the preference above.
