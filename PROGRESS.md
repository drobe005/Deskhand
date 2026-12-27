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

Build steps 1 (Project), 2 (Shell) and 3 (Displays) are done. The menu has the real Displays and Windows tools and a placeholder for Keyboard Lights. 191 tests pass. Nothing is renamed yet: targets, bundle identifier and scripts still say ScreenResize. Step 4 (Keyboard Lights) has not started.

**Displays has not been tried on a real monitor.** Everything below was checked with a mock. See "For Deiondrick to check".

## Build order

- [x] 1. Project
- [x] 2. Shell
- [x] 3. Displays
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

**Step 3, Displays**
- Unplug's logic is in `ScreenResizeCore/Displays/`, behind the `DisplayControlling` protocol. `SystemDisplayControl` is the real one. It keeps the run-time lookup of `SLSConfigureDisplayEnabled` (then `CGSConfigureDisplayEnabled`), `.forSession` changes, and the mirror fallback. Unplug's own folder was only read.
- `DisplaysModel` carries the behaviour over: disconnect all or one, reconnect all or one, mirroring, never turning off the last active display, and forgetting a released display that will not come back.
- Released displays are saved under `displays.released` (Unplug used the bare key `disconnectedDisplays`).
- Shortcut: Unplug's Carbon handler is gone. ⌃⌥⌘D is now a named `KeyboardShortcuts` shortcut, `toggleDisplays`, with that starting value. It can be changed in Settings, Shortcuts. This fixes brief section 7, item 1.
- Status icon: a game controller while a display is released or mirrored, the sliders icon otherwise.
- SwiftUI view, `DisplaysToolView`, replaces Unplug's AppKit menu (section 7, item 5). One view for both layouts. Stacked shows a Disconnect or Reconnect button per display and puts the main action in the card header. Tabbed shows the large button and a switch per display. Both show the mirror switch.
- The Stacked Displays card is tinted and shows the controller icon while a display is released.
- Alerts ("Can't disconnect…", "Couldn't disconnect…") keep Unplug's wording and now go through `ActivationPolicyCoordinator` (section 7, item 6).
- Launch recovery runs at launch, before shortcuts are registered. On quit, displays are reconnected and mirroring stops. Both live in `DisplaysCoordinator` for now. Step 5 moves them into the shared shutdown path and adds the signal handlers.
- Tests: 18 new, all against `MockDisplayControl`. 191 pass. Build has no new warnings.
- Looked at: connected, released, no external displays, disconnect unavailable and mirroring, in both layouts, rendered to images with mock data.

**Different from Unplug or the mockups**
- Display changes are noticed through `NSApplication.didChangeScreenParametersNotification`, not Unplug's `CGDisplayRegisterReconfigurationCallback`. Same purpose, no C callback. Needs checking on a real monitor.
- The mirror switch is in the Stacked card too. The Stacked mockups only show mirroring in the "unavailable" and "mirroring on" states, which would leave no way to turn it on after the "macOS refused" alert suggests it.
- Mockup 3.2 shows a "Mirror to Built-in" button per display when disconnecting is unavailable. Here the per-display control is disabled and the mirror switch below does the job.
- Launch at Login and Quit were in Unplug's menu. They are already in Settings and the shell footer.

**For Deiondrick to check, Displays**
- Quit Unplug first if it is running. It also listens for ⌃⌥⌘D.
- With a real external monitor: ⌃⌥⌘D disconnects and reconnects. The icon changes. The card updates without reopening the menu.
- Disconnect and reconnect one display from the menu, in both layouts.
- Mirror switch on and off.
- Lid closed, then try to disconnect: expect the "Can't disconnect" alert in front of other windows.
- Quit with a display released: it comes back.
- Force quit with a display released, then relaunch: it comes back.
- A favorite-size shortcut must not disconnect displays, and ⌃⌥⌘D must not resize a window.

**Step 2, Shell**
- One status item, now with the `slider.horizontal.3` icon from the mockups.
- New `ShellModel` in Core (`ScreenResizeCore/Shell/`) holds the layout, the selected tab and which cards are open. Preferences are saved under `shell.menuLayout`, `shell.menuOpensCollapsed` and `shell.selectedTool`.
- New `MenuShellView` (`ScreenResize/Shell/`) draws either container, plus one shared footer: "Settings… ⌘," on the left, "Quit ⌘Q" on the right. Panel width went from 300 to 340 points to match the mockups.
- **Stacked:** three cards. Each header shows the tool's icon, name, one status line and a chevron. Clicking a header opens that tool in place. Any number can be open. They all close again each time the menu opens.
- **Tabbed:** a segmented control (Displays, Windows, Lights) over one card. The menu reopens on the tab it was left on.
- Both containers draw a tool through the same `ToolBodyView`, so no tool UI is written twice.
- The old `MenuBarContentView` is now `WindowsToolView` and holds only the Windows controls. Its header, Settings and Quit rows moved to the shell. The size lists, Save Current Size as Custom, the failure banner and the permission button are unchanged.
- `MenuBarModel.toolSummary` gives the shell the Windows status text for all three states: ready, no target window, needs permission.
- Displays and Keyboard Lights are placeholders that say "Not built yet".
- Settings, General: new "Menu layout" section with the two layout choices as drawn in Figma 8.1, and the "Open with tools collapsed" switch. The switch is disabled while Tabbed is chosen.
- Tests: 16 new (13 for the shell, 3 for the Windows summary). 173 pass. Build succeeds with the same two existing warnings.
- Looked at: both layouts, light and dark, and the Settings section, rendered to images from the real view code in a scratch harness with mock data. Not looked at: the menu opening from the real menu bar, because a debug build shares its bundle identifier and preferences with the ScreenResize already running from `~/Applications`.

**Left for later steps, on purpose**
- The Windows card opens straight to the full size list. The mockup's two levels (favorite chips, then "All sizes and custom") are not built. Step 2 only asked for the existing Windows view.
- Header controls on a collapsed card (Disconnect button, Keyboard Lights switch) come with their tools in steps 3 and 4.
- "Tools in the menu" switches in Settings, General come with step 5.
- The five-tab Settings and the rename to Deskhand are steps 6 and later.

**For Deiondrick to check**
- Quit the ScreenResize in `~/Applications` first, then build and open the debug app, so two copies do not fight over the same shortcuts. Accessibility will need granting again for the debug build.
- Open the menu from the menu bar in both layouts. Check the panel resizes cleanly when a Stacked card opens and closes.
- Not confirmed yet, from the brief: Stacked cards expand in place. Try it and say if it feels right.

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
