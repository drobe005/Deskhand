# Deskhand: project log

Running record of what this project is, what has been done, and what is still open. Newest entries go at the top of the Progress section.

## Project

- **What:** one macOS menu bar app that combines Unplug (Displays), ScreenResize (Windows) and KeyBeat (Keyboard Lights).
- **Plan:** `BUILD_BRIEF.md`. Read it before writing code.
- **Rules:** `CLAUDE.md`, carried over from ScreenResize. Still describes ScreenResize until the rename.
- **Repo:** https://github.com/drobe005/Deskhand
- **Local folder:** `~/Documents/Development/Deskhand`
- **Build:** `SCREENRESIZE_DERIVED_DATA="$HOME/Library/Developer/Xcode/DerivedData/Deskhand" ./scripts/build.sh`
- **Test:** `SCREENRESIZE_DERIVED_DATA="$HOME/Library/Developer/Xcode/DerivedData/Deskhand" ./scripts/test.sh`
- **Sources, read only:** `~/Documents/Development/Screen Scaling Tool`, `~/Documents/Development/KeyBeat`, `~/Documents/Development/Unplug`

## Status

Brief section 3 (Setup) and build step 1 (Project) are done. The folder holds an unchanged copy of ScreenResize, including its Quick Picker work, that builds and passes its 157 tests. Nothing is renamed yet and no Deskhand code exists. Step 2 (Shell) has not started.

## Build order

- [x] 1. Project
- [ ] 2. Shell
- [ ] 3. Displays
- [ ] 4. Keyboard Lights
- [ ] 5. Lifecycle
- [ ] 6. Settings
- [ ] 7. First run
- [ ] 8. States
- [ ] 9. Release

## Not in the Figma board yet

The Quick Picker work came from ScreenResize after the brief and the mockups were made. These exist in the code and have no screen in Figma:

- **Quick Picker panel.** A floating panel in the middle of the display, opened by a global shortcut (none set by default). About 460 points wide, three columns of tiles. Header "Resize <app name>" with the current size under it. Each tile has a number badge (1 to 9), a star if it is a favorite, the size, and "Fills display" when the size is larger than the display. Favorites come first, then the visible presets. Footer "Press a number to resize · Esc to close". A warning line appears above the tiles when a resize is partial or rejected, and the panel stays open. It also has a needs-permission message and a no-target-window message. Clicking elsewhere closes it.
- **"Save Current Size as Custom"** row in the Windows menu, below the size lists.
- **Menu rows highlight on hover** with the accent colour, like a native menu, instead of looking like push buttons. Applies to the size rows, Settings and Quit.
- **Settings, new "Preset Sizes" tab.** A list of every built-in preset with a switch to show or hide it in the menu. ScreenResize's tabs are now General, Favorites, Preset Sizes, Custom Sizes, Shortcuts.
- **Settings, Shortcuts.** New "Open Quick Picker" row with the caption "Shows favorites and presets as numbered tiles", below the favorite shortcuts.
- **Settings, General.** When macOS is holding the login item for approval, an orange warning "macOS is waiting for you to allow ScreenResize in Login Items." with an "Open Login Items Settings…" button.

## Progress

### 2026-12-27

**Quick Picker work brought in**
- Deiondrick said yes to bringing in the uncommitted work from the `Screen Scaling Tool` folder. Copied its working files over the committed copy: 10 changed files, 6 new Swift files and `docs/DESIGN-apple-swiftui.md` (a design-format reference downloaded in October, not written for this project).
- Nothing was edited after copying. Build succeeded with the same two warnings. Tests passed, 157 tests, 0 failures.
- What it adds is listed under "Not in the Figma board yet" above.
- The work is still uncommitted in the original folder. It is now also in this repo.

**Setup (brief section 3)**
- The Deskhand folder was not a git repo and the GitHub repo was empty. Ran `git init` on `main`, added the GitHub repo as `origin`, committed `BUILD_BRIEF.md` as the first commit and pushed it.

**Step 1, Project**
- Copied ScreenResize in from its last commit, `5f4c2ce` ("Fix release script clobbering stale ~/Applications build"), using `git archive`. That brings the tracked files only: no `.git`, no `build/`, no `.claude/`, no `.DS_Store`.
- No file was changed after copying. Targets, scheme, bundle identifier and scripts all still say ScreenResize.
- Build: `./scripts/build.sh` succeeded (Debug). Two existing compiler warnings in `ScreenResizeCore/AXWindowManager.swift` lines 232 and 242 about unsafe pointers to a generic value. Not touched.
- Tests: `./scripts/test.sh` passed, 133 tests, 0 failures. `check-ui-literals.sh` passed as part of it.
- The scripts' default build output folder is `~/Library/Developer/Xcode/DerivedData/ScreenResize`, the same one the original project uses. To keep the two apart without editing a script, the build and test were run with `SCREENRESIZE_DERIVED_DATA` pointing at `~/Library/Developer/Xcode/DerivedData/Deskhand`. The default changes when the targets are renamed.
- The three source folders were only read. `Screen Scaling Tool` shows the same 17 uncommitted entries before and after.

**Noted for later steps**
- Signing (brief section 7, item 7): this Mac has both "Apple Development: Deiondrick Roberts" and "Developer ID Application: Deiondrick Roberts" certificates. ScreenResize's `CLAUDE.md` says there is no stable identity on this machine, which is out of date. Debug can be signed with the Apple Development certificate, as KeyBeat does.
- The project's deployment target is macOS 14.0. The brief needs 14.2.
- `xcbeautify` is not installed, so the scripts print raw `xcodebuild` output. Harmless.
- `xcodebuild` prints "CoreSimulator is out of date" and a CoreDevice plug-in error on every run. These are about iOS device support in this Xcode install and do not affect the macOS build.

## Carried over from KeyBeat, never tested

From KeyBeat's `PROGRESS.md`. Check these once Keyboard Lights is in.

- Start at login
- Colour themes, by eye
- Sleep and wake
- Switching audio output mid-song
- Switching the keyboard to Bluetooth
