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

Brief section 3 (Setup) and build step 1 (Project) are done. The folder holds an unchanged copy of ScreenResize that builds and passes its tests. Nothing is renamed yet and no Deskhand code exists. Step 2 (Shell) has not started.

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

## Open questions for Deiondrick

1. **Uncommitted Quick Picker work in ScreenResize.** The `Screen Scaling Tool` folder has work from 2026-10-15 that was never committed: 10 changed files and 6 new ones (`QuickPicker`, `QuickPickerPanel`, `QuickPickerView`, three new test files, and `docs/DESIGN-apple-swiftui.md`). The brief was written from the GitHub version, which does not have it, so the copy here is the committed version. The uncommitted version was tested in a scratch folder and it builds and passes 157 tests. Decide: bring it into Deskhand, or leave it out. It is not backed up anywhere except that folder.

## Progress

### 2026-12-27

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
