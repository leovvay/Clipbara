# LOCAL PATCH: leovvay's build of Clipbara

This is not an official Clipbara release. It is upstream Clipbara
([mobrava/Clipbara](https://github.com/mobrava/Clipbara)) with a set of
memory and speed fixes, built for one Mac. The About tab says
"Local build" under the version number.

Current base: upstream release **v1.5.7** (tag `v1.5.7`, `5da51b3`), so the
app reports 1.5.7 (53). Moved onto it on 2026-12-13; before that the base was
1.5.6 (`261d6e2`).

## Branches

| Branch | Based on | What it holds |
|---|---|---|
| `perf/memory-and-speed` | the latest upstream release tag | The fixes, one per commit, written to be merged upstream |
| `local/leovvay` | `perf/memory-and-speed` | The same code plus the commits marked `LOCAL:` (this file, the build script, the build marker, update checks off, the thumbnail cache emptied on hide) and one fix waiting to go upstream (see below) |
| `archive/<version>/…` | | The two branches as they were on an older base, kept when they are moved to a new one |

Remotes in this clone: `origin` is `leovvay/Clipbara`, `upstream` is
`mobrava/Clipbara`.

Upstream pull requests were opened from `perf/image-memory`,
`perf/bounded-history-queries` and `perf/sqlite-indexes` (together the same
fixes as `perf/memory-and-speed`). Moving to a new release does not touch
those branches: a push there changes the open pull requests.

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

Measured on synthetic histories: idle memory at 10,000 clips went from
208-314 MB to about 35 MB, and one text copy from about 1.3 s of
main-thread time to about 30 ms.
Checked again on the 1.5.7 base (2026-12-13, 10,000 clips, official 1.5.7
against this branch): idle 208 MB against 34 MB; a text copy 1.3-1.4 s
against 12-55 ms (the Mac was busy; the branch on its old base measured the
same in that session); copies with image cards in front peak at 628 MB
against 50 MB; 600 cards browsed and the panel closed, 403 MB against 124 MB.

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
- Empty the thumbnail cache when the panel has hidden
  (`ThumbnailImageCache.removeAll()`, called from the history row's
  `panelController.isVisible` handler in `CardGridView`, which runs for every
  hide whichever tab is shown). Each decoded thumbnail also keeps a Core
  Animation copy of itself alive, so after browsing the cache held up to twice
  its 24 MB limit in the background: on synthetic histories the footprint
  after browsing and closing the panel went from 124-133 MB to 79-97 MB.
  It frees nothing after a short look at the first cards (those keep their own
  pictures). It is local for now: it is not on `perf/memory-and-speed` or in
  the upstream pull requests.

Check it on the installed app after the panel has been open and closed again:

```sh
footprint Clipbara
```

"CG Raster Data" should be near zero (or missing; image cards that are still
in view when the panel closes keep about 1 MB each) and "CoreAnimation" about
1-2 MB. Before this fix, after browsing, they held the decoded thumbnails and
their Core Animation copies (tens of MB).

## Waiting to go upstream

One commit on `local/leovvay` is not marked `LOCAL:`: "Drop sizes of deleted
image clips without reading any image". It fixes fix 8 above and is written
to be sent upstream with it (pull request #102, `perf/image-memory`); until
then it lives only here, after the `LOCAL:` commits. When upstream has it,
it drops out on the next rebase.

At launch, fix 8 dropped the saved sizes of deleted clips by fetching every
image clip, which read their data too and left the app 12-14 MB larger for
minutes to hours after each launch on a history that had been used. Now the
saved clips are only counted, in chunks; a chunk that comes up short is split
until the missing clips are found, and no clip is read.

The bundle identifier (`com.minsang.PasteClip`), the store location
(`~/Library/Application Support/com.minsang.PasteClip/`) and the preferences
domain are the same as upstream, so history and settings carry over in both
directions.

## Build

```sh
git switch local/leovvay
git status --short                     # must print nothing: the build takes the working tree
git fetch origin && git status -sb     # and the tip should be the pushed one (no ahead/behind)
bash scripts/build-local.sh            # → build/local/Clipbara.app
```

It runs `xcodegen`, archives the `Clipbara` scheme in Release, and signs it the
way `scripts/build-release.sh` signs the DMG app: ad-hoc, Sparkle's XPC
services, Autoupdate and Updater.app first, then the framework, then the app
with the identifier-based designated requirement and
`Clipbara-Distribution.entitlements` (no App Sandbox, as shipped). It does not
make a DMG, touch `appcast.xml` or install anything.

Do not build and launch a Debug build of this branch unless you mean to: it
has the real bundle identifier and opens the real history.

## Install

1. Check what is installed now: the About tab, or
   `plutil -extract ClipbaraLocalBuild raw -o - /Applications/Clipbara.app/Contents/Info.plist`
   (prints the marker on a local build, "Could not extract value" on an
   official one).
2. Quit Clipbara (menu bar icon > Quit Clipbara).
3. Only when the installed app is an official build (first install): keep it
   for going back, as a zip (an unzipped second copy would share the bundle id
   and the `clipbara://` scheme, and macOS could launch it instead, with
   automatic updates on):
   `ditto -c -k --keepParent /Applications/Clipbara.app ~/Clipbara-official-$(plutil -extract CFBundleShortVersionString raw -o - /Applications/Clipbara.app/Contents/Info.plist).zip`
   When a local build is installed (an update), skip this: zipping it would
   keep a patched build under an "official" name. The zip from the first
   install stays the way back.
4. Replace it: `rm -rf /Applications/Clipbara.app && ditto build/local/Clipbara.app /Applications/Clipbara.app`
5. `xattr -cr /Applications/Clipbara.app`, then open it.
6. If pasting into the active app stops working, turn Clipbara off and on
   again in System Settings > Privacy & Security > Accessibility. The grant
   made for the official build (Developer ID) does not match the ad-hoc
   signature; once granted to a local build, it carries over to the next one,
   since every local build has the designated requirement
   `identifier "com.minsang.PasteClip"`.

On the first launch of a local build the app adds two indexes to the history
database (about 0.15 s at 10,000 clips; the launch backup is taken before
that) and starts `ImageSizes.plist` next to it. Later builds find both in
place.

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
new=v1.5.8                         # the new upstream tag
oldbase=1.5.7                      # the version the branches are on now (see "Current base")
git fetch upstream --tags
old=$(git rev-parse perf/memory-and-speed)    # remember where the fixes were
oldlocal=$(git rev-parse local/leovvay)
oldbasesha=$(git merge-base "$old" "$new")    # the old base, for the range-diff
git switch perf/memory-and-speed
git rebase "$new"                  # a fix upstream took as is becomes empty and drops out
git rebase --onto perf/memory-and-speed "$old" local/leovvay   # only the commits after perf/memory-and-speed move
git range-diff "$oldbasesha..$old" "$new..perf/memory-and-speed"   # "=" means unchanged
git range-diff "$oldbasesha..$oldlocal" "$new..local/leovvay"
```

Then update this file (the "Current base" line and anything else that names
the old version), amend it into the last `LOCAL:` commit that changes this
file, and check the version: `git show HEAD:Clipbara/Info.plist | grep -A1 -E 'CFBundle(ShortVersionString|Version)<'`.

Before the force-push, keep the old tips on `origin`, so nothing is lost:

```sh
git push origin "$old:refs/heads/archive/$oldbase/perf-memory-and-speed" \
                "$oldlocal:refs/heads/archive/$oldbase/local-leovvay"
git ls-remote origin 'refs/heads/archive/*'    # both must be listed
git push origin --force-with-lease="perf/memory-and-speed:$old" \
                --force-with-lease="local/leovvay:$oldlocal" \
                perf/memory-and-speed local/leovvay
```

Then build from the pushed tip (see "Build").

The `--onto` form matters: a plain `git rebase perf/memory-and-speed` on
`local/leovvay` would replay the old copies of the fixes on top of the new
ones whenever one of them needed a conflict fix.

If a commit conflicts, keep upstream's version of the surrounding code and
reapply the fix; the commit message says what the fix is for. Upstream
squash-merges pull requests, so a merged fix does not always drop out by
itself: when a commit conflicts with, or duplicates, a squashed copy of
itself, keep upstream's version and drop the commit (`git rebase --skip`).
If upstream has merged all of the fixes, go back to the official build
instead.

A rebase without conflicts is not proof that the fixes still work. Look at
what upstream changed (`git log -p "$oldbasesha..$new"`) against the places
where the fixes depend on the panel being shown, hidden or redrawn:

- `CardGridView` (the history row): it grows by a page as the selection or
  the scroll nears the end, and goes back to one page when
  `panelController.isVisible` turns false (a hidden row can still hold two
  pages: the scroll position stays near the end and loads the next one); the
  search and filters reach the store through its request. The same handler
  empties the thumbnail cache (the `LOCAL:` fix above).
- `NavigationBarView`: the Clear History count is taken when the panel opens
  (`panelPresentationID`), when History is shown, and after each save while
  `panelController.isVisible` is true.
- `ImageCardContent`: decodes the thumbnail for the card's width when the
  card is drawn (`.task` keyed by clip and size).
- `AppState.start` reads image sizes in the background; `ClipbaraApp` adds
  the indexes after the launch backup.

If upstream adds a way to show or hide the panel, check it still sets
`isVisible` and calls `markPanelPresented()`.

## Go back to the official build

Any of these works; history and settings stay:

- "Check for Updates…" once a release newer than the current base (1.5.7)
  is out.
- Unzip the official app kept at the first install
  (`~/Clipbara-official-<version>.zip`) and put that `Clipbara.app` in
  `/Applications` (after quitting Clipbara and removing the patched app). It
  may be older than the current base; "Check for Updates…" then brings it up
  to date.
- The DMG from https://github.com/mobrava/Clipbara/releases, or
  `brew reinstall --cask mobrava/tap/clipbara` if it came from Homebrew.

The official build opens the same store: the schema is unchanged, it ignores
the two extra SQLite indexes, and it never reads `ImageSizes.plist` (safe to
delete). Automatic update checks come back on with the official Info.plist,
unless you wrote the preference above.
