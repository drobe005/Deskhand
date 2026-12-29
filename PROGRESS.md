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

All nine build steps are done: Project, Shell, Displays, Keyboard Lights, Lifecycle, Settings, First run, States, Release. The app is now **Deskhand.app** with bundle identifier `com.deiondrickroberts.Deskhand`. The Xcode project, targets, folders and scripts still say ScreenResize inside. 247 tests pass. A signed Release DMG builds; it has not been notarized yet.

**First real launch was on 2026-12-29.** The app starts, shows its menu bar icon and the welcome window, and shuts down cleanly on a signal. The welcome window, the menu, resizing windows and all five Settings tabs have now been tried for real and work. Still not tried: Keyboard Lights on the keyboard and with audio, Displays on a monitor, sleep, and the global shortcuts. The shortcut recorders were replaced and now work. See "For Deiondrick to check" under each step.

## Build order

- [x] 1. Project
- [x] 2. Shell
- [x] 3. Displays
- [x] 4. Keyboard Lights
- [x] 5. Lifecycle
- [x] 6. Settings
- [x] 7. First run
- [ ] 8. States
- [ ] 9. Release

## Not in the Figma board yet

The Quick Picker work came from ScreenResize after the brief and the mockups were made. These exist in the code and have no screen in Figma:

- **Quick Picker panel.** A floating panel in the middle of the display, opened by a global shortcut (none set by default). About 460 points wide, three columns of tiles. Header "Resize <app name>" with the current size under it. Each tile has a number badge (1 to 9), a star if it is a favorite, the size, and "Fills display" when the size is larger than the display. Favorites come first, then the visible presets. Footer "Press a number to resize · Esc to close". A warning line appears above the tiles when a resize is partial or rejected, and the panel stays open. It also has a needs-permission message and a no-target-window message. Clicking elsewhere closes it.
- **"Save Current Size as Custom"** row in the Windows menu, below the size lists.
- **Menu rows highlight on hover** with the accent colour, like a native menu, instead of looking like push buttons. Applies to the size rows, Settings and Quit.
- **Preset visibility.** A switch per built-in preset to show or hide it in the menu. Since step 6 this is the "Show in menu" column of the Windows tab, which Figma 8.3 does show.
- **Settings, Shortcuts.** New "Open Quick Picker" row with the caption "Shows favorites and presets as numbered tiles", below the favorite shortcuts.
- **Settings, General.** When macOS is holding the login item for approval, an orange warning "macOS is waiting for you to allow ScreenResize in Login Items." with an "Open Login Items Settings…" button.

## Progress

### 2026-12-29

**Fixed: the menu stays open behind Settings**
- "Settings…" in the menu is now a button that opens Settings and closes the menu. `SettingsLink` opened Settings and left the menu up.
- `MenuBarExtra` cannot close its own window. Three ways were tried on the real app: closing the window (works, but the next click on the icon then does nothing), clicking the status item in code (the button is not reachable on macOS 27), and sending the menu the Escape key (works, and the next click opens it). The app uses Escape. See `MenuPanel` in `MenuShellView.swift`.
- Checked on the real app: open the menu, click Settings…, the menu closes; one click on the icon opens it again.
- Deiondrick said on this date that he is building Deskhand for himself, so notarizing, a GitHub release and an app icon are optional.

**Step 9, Release**
- The release scripts now build Deskhand: `release-config.sh` (shared settings), `sign-for-notarization.sh`, `make-dmg.sh` (new), `notarize.sh`, `build-and-notarize.sh`, `release.sh`. `monitor-notarization.sh` is deleted: it watched a temporary file from an old session.
- They ship a signed DMG with an Applications shortcut, as CLAUDE.md always said. ScreenResize's scripts made a ZIP.
- No more fixed paths to this Mac's home folder or to the Screen Scaling Tool repo. `release.sh` publishes to whichever repo it runs in and refuses a tag that does not match the app's version, or uncommitted changes.
- Notarization uses a notarytool keychain profile, `Deskhand-Notarization`. The old script had the Apple ID written in it and passed the password on the command line.
- The signing script checks its own result and stops if anything is off: identifier, team, Developer ID, hardened runtime, timestamp, no `get-task-allow`.
- Fixed: a Release build failed, because the scheme built the test bundle for Running and `@testable import` cannot compile in Release. The test bundle is now built for Testing only.
- Fixed: the project said `CODE_SIGN_FLAGS`, which Xcode ignores. It is now `OTHER_CODE_SIGN_FLAGS`.
- The default build folder is now `DerivedData/Deskhand`, where every build of this project has gone so far.
- Checked: `./scripts/build-and-notarize.sh --skip-notarize` passes. 247 tests pass. The DMG holds a universal `Deskhand.app` 0.1.0 (arm64 and x86_64), Developer ID signed, hardened runtime on, timestamped, framework included.
- **Not done: notarization.** The keychain profile does not exist yet and only Deiondrick can create it. Nothing has been sent to Apple and no GitHub release was made.
- **Not verified: Keyboard Lights under the hardened runtime.** KeyBeat never ran with it. If the audio tap is silent or refused in the Release build, the likely fix is the `com.apple.security.device.audio-input` entitlement. Try it before a release.
- Open: there is no app icon, so the DMG and Finder show the generic one. The version is still ScreenResize's 0.1.0.
- The Xcode project, targets, folders and module names still say ScreenResize. The brief asked for the scripts only.

**Step 8, States**
- Walked Figma sections 3, 4 and 5, thirteen states, and rendered each from the app's own views with mocked models.
- Displays and Keyboard Lights already had every drawn message. Windows did not: its messages used ScreenResize's older wording.
- Windows messages now match section 4: "Slack stopped at … You asked for …", "… can't be resized. Its window has a fixed size.", "… is larger than this display, so the window was fitted to …", "No window to resize" with "Click a window in another app, then open this menu again.", and the permission text.
- New `WarningBanner` (`ScreenResize/Shell/WarningBanner.swift`): the orange box, used by all three tools.
- `ToolSummary.needsAttention`: the status line is orange for "Needs Accessibility access", "Keyboard not found" and "Can't hear audio". Windows shows an orange lock while it waits for access.
- Displays without the disconnect call (3.2, 3.3): a Stacked row now offers "Mirror to Built-in", the warning hides while mirroring, and the separate mirroring switch is hidden because the row does its job. Tabbed keeps the switch.
- Deviation: sizes in messages keep "pt" ("1280 × 800 pt"). The mockups leave it out. The status line already says pt, and CLAUDE.md wants the unit visible.
- Not reachable on this Mac for real: 3.2 and 3.3 need a macOS without the disconnect call, and 3.4, 3.5 need a refused disconnect. They are covered by tests and renders only.
- Tests: 247 pass. Existing tests were extended for the new wording and for `needsAttention`.
- For Deiondrick to check on the real app: 4.3 to 4.5 by resizing a fixed-size window (System Settings) and a window with a minimum size; 5.2 to 5.5 with the keyboard.

**Own shortcut recorder**
- Deiondrick confirmed the package's recorder does not work with real key presses either: it takes focus, shows a caret and types the keys as text.
- `ScreenResize/Settings/ShortcutRecorder.swift` replaces it. A button starts recording and one key monitor takes the next key press. There is no text field. The package still stores the shortcuts and registers the hotkeys.
- While recording, every hotkey is off, so pressing one that is already assigned reaches the recorder. They come back when recording ends or the app loses focus.
- Refused, with a line under the control saying why: a key with no Control, Option or Command; a shortcut another row already has; a shortcut macOS uses. Escape cancels. Delete removes.
- The Shortcuts tab is now in the mockup's order: Displays, Windows, Keyboard Lights. The old order only existed to keep the package's recorder working.
- Tried on the real app: recorded Control-Option-P for Quick Picker, pressed it, and the Quick Picker opened. Control-Option-Command-D for Keyboard Lights was refused as already used by Displays.
- Settings, Keyboard Lights now says "Checked when turned on" for the keyboard while the show is off.
- Still open: the menu panel stays open behind Settings.
- Tests: 247 pass. The recorder is in the app target, so it has no unit tests.

**First test run on the real app**
- Run by Claude driving the Mac, after Deiondrick allowed Deskhand in System Settings.
- Worked: the welcome window (Allowed, Continue, Back, both layout cards, Done), the menu panel, the Windows card with all 15 presets, resizing a TextEdit window (1280 × 720 exact, 1920 × 1080 filled the display as labelled, 640 × 480), all five Settings tabs with the window resizing to fit each, quitting cleanly, and relaunching with no welcome window.
- Worked: the Accessibility grant survived a rebuild, which is what the signing change was for.
- **Fixed:** the Windows row in the welcome window stayed on its button after access was allowed, until something activated the app. It now re-checks once a second while it waits. 1 new test, 247 pass.
- **Open, shortcut recorders:** clicking a recorder focused it with a text caret and it kept saying "Record Shortcut". Simulated key presses were not captured; two of them were typed in as text. That is the failure ScreenResize documented for the old package version. It may be an effect of simulated input, so it needs one real try: click a recorder and press a shortcut.
- **Open, small:** the menu panel stays open behind Settings after clicking "Settings…".
- **Open, small:** Settings, Keyboard Lights shows "Not connected" while the show is off, whether or not the keyboard is plugged in, because the keyboard is only looked for when the show is on.
- Not tested: Keyboard Lights (needs the keyboard and the audio prompt), Displays (no external display was attached), sleep, the global shortcuts.

**Renamed to Deskhand, and first real launch**
- The built app is `Deskhand.app` and its bundle identifier is `com.deiondrickroberts.Deskhand`. This was planned for step 9 and brought forward: with the old ScreenResize uninstalled, a new app calling itself ScreenResize in System Settings was only confusing. The identifier is now fixed and must not change.
- Not renamed: the Xcode project, target names, folders, the `ScreenResizeCore` module and the release scripts. Those are step 9.
- Text the user sees no longer says ScreenResize.
- **Debug builds are signed with the Apple Development certificate** instead of ad-hoc. The signature now names the identifier and the certificate, so the Accessibility grant survives rebuilds. `CLAUDE.md` said there was no certificate on this machine; there are two, and that section is rewritten.
- Found on macOS 27: the Accessibility pane is now "System & App Protection Override", and asking for access does not add the app to the list. It waits under the + button as "Recently Requested", then macOS shows a choice between "Override System Protections" and "Choose Apps", then a sheet where each of five items must be confirmed. The welcome window's note now mentions the + button.
- First launch: menu bar icon and welcome window appear. Quitting by signal logged "shut down: keyboard lighting restored, displays reconnected".
- The old settings file went with the uninstall, and the new identifier has its own, so the app starts with no favorites, custom sizes or shortcuts.
- Tests: 246 pass. Build has no new warnings.

**For Deiondrick to check, after the rename**
- System Settings shows Deskhand.app under + as "Recently Requested" after clicking "Allow Accessibility…" in the welcome window.
- After allowing it, the Windows row reads "Allowed" within a couple of seconds.
- After the next rebuild, the app is still allowed without doing any of that again.
- Not tested: whether "Choose Apps" (the per-app choice) is enough for the app to count as allowed.

**Step 7, First run**
- The welcome window is two steps, as in Figma section 7. Step 1, "Three tools, one menu bar icon", lists the three tools with a status or a button each: Displays "Ready", Windows "Allow Accessibility…", Keyboard Lights "Turn On". Step 2, "Pick your menu layout", has the same Stacked and Tabbed cards as Settings. "Step 1 of 2", Continue, Back and Done as drawn.
- It shows once. Done, or closing the window, marks it finished (`shell.firstRunCompleted`).
- It comes back if Windows loses Accessibility access it once had, as the mockup note says. Then it is one step, titled "Windows needs Accessibility access again", with a Done button. It closes by itself when access returns.
- The rules live in `FirstRunModel` in Core, so they are tested without a window.
- ScreenResize's old onboarding text is gone. It was a single screen that stayed up until Accessibility was granted.
- Tests: 11 new (F1 to F11). 246 pass. Build has no new warnings.
- Looked at: both steps, step 1 with everything granted in dark mode, and the lost-access reminder, rendered to images with mock data.

**Different from the mockups, or not drawn**
- **After "Allow Accessibility…" is clicked once, the button becomes "Open System Settings…"** and a short note appears under the list saying where to turn it on and that the app cannot see inside windows. macOS shows its own prompt only once per app, so a second click on the first button would do nothing.
- **Skipping Accessibility on first run does not bring the window back.** Only losing access that was granted does. Closing the reminder also stops it, until access is granted and lost again. Otherwise the window would open on every launch for anyone who does not want the Windows tool.
- **Granting Accessibility no longer closes the window during first run**, because step 2 is still to come.
- Extra statuses the mockup does not draw: "Allowed" and "On" in green once a tool is set up, "Turned off" for a tool that is off in General, "Mirroring only" if this Mac cannot disconnect displays, and "Open Privacy Settings…" if audio access was refused.
- The window title is "Welcome". It was "Welcome to ScreenResize".

**For Deiondrick to check, first run**
- First launch: the welcome window opens at step 1. Because preferences are shared with ScreenResize until the rename, it will also show once for you now.
- "Allow Accessibility…" brings up the macOS prompt. Once allowed, the row reads "Allowed" and the window stays open.
- "Turn On" starts Keyboard Lights and brings up the audio prompt.
- Continue, Back and Done work, and the layout picked in step 2 is the one the menu uses.
- Quit and relaunch: the window does not come back.
- Rebuild the app (which drops the Accessibility grant) and launch: the one-step reminder appears. Allow access: it closes by itself.
- Close the reminder without allowing: it stays away on the next launch.
- Not confirmed yet, from the brief: first run is two steps, and the second asks for the layout. Say if you want it kept.

**Step 6, Settings**
- Settings is five tabs, as in Figma section 8: General, Displays, Windows, Keyboard Lights, Shortcuts. The old Favorites, Preset Sizes and Custom Sizes tabs are gone; their contents are in the Windows tab. Window width went from 460 to 540 points.
- The code is in `ScreenResize/Settings/`, three files. Every tab is built from the same few pieces (`SettingsGroup`, `SettingsRow`), so they look alike.
- **General:** layout choice, "Open with tools collapsed", "Tools in the menu", "Launch at login" with the login-approval warning from 8.6. The warning names the app from the bundle, so it will say Deskhand after the rename.
- **Displays:** the shortcut, shown but not editable here, and a "Connected now" list that marks each display Main, Connected, Mirrored or Disconnected.
- **Windows:** one list of every preset with a star and a "Show in menu" switch, then custom sizes with a star, a remove button and the Width × Height row. Sizes read "2560 × 1440" with the label beside them.
- **Keyboard Lights:** keyboard and system-audio status, "Normal lighting when music stops", Mode and Visualizer colours.
- **Shortcuts:** every global shortcut, grouped by tool. Favorite rows show the size they point at, or "Empty slot".
- New global shortcut, "Turn keyboard lights on or off". It has no starting value, so nothing happens until one is recorded. It is unregistered while Keyboard Lights is turned off in General.
- `KeyboardLightsModel.audioAccess` tells Settings whether audio is allowed, refused or not yet tried.
- Tests: 1 new. 235 pass. Build has no new warnings.
- Looked at: all five tabs, and the Windows tab in dark mode, rendered to images with mock data and a stand-in for the shortcut recorder.

**Different from the mockups**
- **Shortcuts order.** The mockup has Displays first. Here Windows is first, then Displays, then Keyboard Lights. ScreenResize found that a single recorder placed above the five favorite recorders ignored clicks and keys, so the arrangement that is known to work was kept. The reason is written at the top of `ShortcutsSettingsView.swift`. If the mockup order works when tried, swapping it is a small change.
- **Displays tab shortcut is read-only**, with "Change it in Shortcuts" under it. Same reason: a recorder as the first thing in a tab is the case that failed before.
- **Displays footer** drops the mockup's "Nothing is saved to disk". The app does save which displays it turned off, so they can be brought back after a crash.
- **System audio access** says "Asked when turned on" until the show has been on. macOS gives no way to check this permission without starting to listen. When refused, the row shows an "Open Privacy Settings…" button.
- Settings tabs are not built on `Form`, because the shortcut recorder does not work inside one. The cards are drawn by hand to look like the mockup.

**For Deiondrick to check, Settings**
- Open Settings and click through all five tabs. The window should resize to fit each one.
- Shortcuts: record a shortcut in every row, including the two that are not favorites, and "Turn keyboard lights on or off". Each must capture the keys, not type them as text. This is the part most likely to be broken, and it cannot be checked without a real window.
- Press the new Keyboard Lights shortcut: the show turns on and off.
- Windows: star and unstar a preset, turn "Show in menu" off, add and remove a custom size, and confirm the menu follows each change.
- Windows: the preset list scrolls inside its card.
- Displays: disconnect a display from the menu and reopen the tab: it reads Disconnected.
- Not confirmed yet, from the brief: Mode and Visualizer colours are now in Settings as well as the menu. Say if you want them in both.
- Not confirmed yet, from the brief: the Keyboard Lights shortcut now exists. Say if you want it kept.

### 2026-12-27

**Step 5, Lifecycle**
- New `AppLifecycle` in `ScreenResizeCore/Shared/` owns three things: launch recovery, turning a tool on or off, and the one shutdown path.
- **Shared shutdown** (brief section 7, item 2): `AppLifecycle.shutdown()` restores keyboard lighting, reconnects displays and stops mirroring. It runs once however many times it is called. Quit from the menu and logout reach it through `willTerminate`. `SIGTERM`, `SIGINT` and `SIGHUP` reach it through the new `SignalTrap`, which then exits. This closes the gap left in step 4.
- **Launch recovery** (item 3): displays first, then the keyboard, both before any tool starts, and both even for a tool that is turned off.
- **Per-tool on and off:** Settings, General has a new "Tools in the menu" section with a switch per tool. Saved under `shell.disabledTools`. Off means:
  - hidden from the menu in both layouts;
  - its global shortcuts are unregistered (Displays: ⌃⌥⌘D. Windows: the five favorite shortcuts and Quick Picker);
  - Displays: every display is reconnected and mirroring stops;
  - Keyboard Lights: no audio tap and no keyboard connection. Its own on/off switch keeps its setting for when the tool comes back.
- The keyboard driver no longer connects when the app starts. It connects when the tool is turned on, and lets go when it is turned off. For launch recovery with the tool off, it connects only if a crashed run left lighting to put right, and lets go once that is done.
- Tabbed: if the tab last used belongs to a tool that is now off, the first tool that is on is shown. With every tool off, the menu says so and points to Settings.
- The Accessibility welcome window now only appears while the Windows tool is on, since it is the only tool that needs it.
- Sleep: when the Mac is about to sleep, a running light show hands the keyboard its normal lighting. It takes over again when there is music after waking.
- `DisplaysCoordinator` now only shows alerts. `KeyboardLightsCoordinator` is gone. `LifecycleCoordinator` in the app target connects `AppLifecycle` to launch, quit, signals and sleep.
- Tests: 18 new (14 lifecycle, 4 Keyboard Lights). 234 pass. Build has no new warnings. The signal trap is tested with a real signal (`SIGUSR2`) sent to the test process.
- Looked at: the menu with one tool off in each layout and with every tool off, rendered to images.

**Different from the brief or not done**
- With the Windows tool off, its shortcuts are off and it is hidden, but the app still tracks which app is in front. That is one notification observer and costs nothing measurable; stopping it would mean rebuilding `MenuBarModel`.
- Nothing is done for Displays on sleep or wake. Unplug did nothing either.
- Force Quit (`SIGKILL`) cannot be caught by any app. Launch recovery covers it.
- The "Tools in the menu" section was built from the brief's wording. Check it against Figma 8.1 in step 6.

**For Deiondrick to check, Lifecycle**
- Quit from the menu with a display released and music playing: the display comes back and the keyboard returns to normal.
- Same, but end the app with `kill <pid>` in Terminal (that is `SIGTERM`). Expect the same result, and a "caught signal 15" line in `~/Library/Logs/Deskhand.log`.
- Same, but log out.
- Same, but Force Quit, then relaunch: both are put right at launch.
- Turn each tool off in Settings: it leaves the menu at once, in both layouts, and its shortcut stops working. Turn it on: it comes back.
- Turn Displays off while a display is released: the display comes back.
- Turn Keyboard Lights off mid-show: the keyboard returns to normal and the orange audio-recording dot in the menu bar goes away.
- Sleep the Mac mid-show, then wake it: the keyboard is normal while asleep and the show resumes with the music.

**Step 4, Keyboard Lights**
- KeyBeat's engine is in `ScreenResizeCore/KeyboardLights/`. `Analyzer`, `AudioTap`, `KeyLayout` and `BarTheme` are copied with small changes. `Engine` became `KeyboardLightsModel` and `Keyboard` became `KeychronKeyboard`. KeyBeat's own folder was only read.
- The keyboard and the audio sit behind two protocols, `KeyboardLighting` and `AudioLevelSource`, so the model is tested with mocks. No test touches a keyboard or asks for audio permission.
- No `Engine.shared`. The app makes one `KeyboardLightsModel` and hands it to the views, like the other two tools.
- Preferences are all under `lights.`: `enabled`, `mode`, `theme`, `smoothness`, `sensitivity`, `maxBrightness`, `idleBrightness`, `restoreWhenQuiet`, `debug`, `debugSilent`, plus the crash-safe copies `originalLighting` and `originalPerKeyPackets`. A test checks none of KeyBeat's bare keys are written. This fixes brief section 7, item 2. KeyBeat's own saved settings are not read, so the tool starts from the defaults.
- Threads (section 7, item 8): all USB work now runs on its own queue (`deskhand.lights.hid`), including the keyboard's callbacks, which KeyBeat ran on the main run loop. Audio still runs on its own queue. The analyzer's shared values are behind one lock. The 40-a-second lighting loop stays on the main actor but only does arithmetic and hands frames to the USB queue. Builds with no new warnings.
- The live meter is a separate small model, so its 20 updates a second redraw the meter and nothing else in the menu.
- SwiftUI view, `KeyboardLightsToolView`, from KeyBeat's `ControlPanel`: meter, the four modes, mode description, Colours (Visualizer only), the four sliders and "Normal lighting when music stops". Tabbed shows everything. Stacked shows the meter and modes, with the rest behind "Fine-tune", which opens in place.
- The on/off switch is in the card header in both layouts, and works while a Stacked card is collapsed.
- States from Figma section 5: Off, Keyboard not found, Can't hear audio (with "Open Privacy Settings…"), No music playing, and the orange "pulsing instead" note for keyboards that cannot show bars.
- Log file is now `~/Library/Logs/Deskhand.log` (`appLog`, was `klog`).
- `Info.plist` has `NSAudioCaptureUsageDescription`. Deployment target went from 14.0 to 14.2, which the audio tap needs.
- On quit from the menu, the keyboard gets its normal lighting back before the app exits. This lives in `KeyboardLightsCoordinator` for now.
- Tests: 25 new. 216 pass.
- Looked at: both layouts, every state above, light and dark, rendered to images with mock data.

**Different from KeyBeat or the mockups**
- **Starts off.** KeyBeat started on. Here the tool is off until switched on, because switching it on is what makes macOS ask for audio permission (mockup 5.1).
- Launch recovery: if the last run died mid-show and the tool is now off, the keyboard is put back to normal as soon as it connects. KeyBeat only did this when the tool was on.
- Mockup 5.4 (No music playing) shows only the meter and a note. Here the mode buttons and Fine-tune stay too, so the mode can be changed while music is paused.
- The mockups show the problem status ("Keyboard not found", "Can't hear audio") in orange in the card header. It is grey here, like every other status line.
- "Start at login" was in KeyBeat's panel. It is already in Settings.
- The meter is redrawn from scratch with the Classic colours. It does not follow the chosen colour theme.

**Left for step 5, on purpose**
- KeyBeat restored the keyboard when it was killed by a signal (SIGTERM, SIGINT, SIGHUP). That is not here yet. Until step 5, a killed app leaves the keyboard on the show's lighting until the next launch puts it right.
- One shared shutdown path for Displays and Keyboard Lights.

**Not checked for release**
- The Release build turns on the hardened runtime. Whether the audio tap needs an entitlement there is unknown. Check in step 9.

**For Deiondrick to check, Keyboard Lights**
- Quit KeyBeat first. It was running while this was built, and two apps driving one keyboard will fight.
- The K2 HE was on Bluetooth while this was built. Plug it in by USB. On Bluetooth, expect "Keyboard not found".
- Switch the tool on: macOS should ask for audio permission, naming this app.
- Play music and try all four modes. Visualizer should draw bars on the keys.
- Try each colour theme in Visualizer.
- Pause music for more than five seconds: the keyboard goes back to its normal lighting and the card says "No music playing". Play again: it takes over.
- Switch the tool off: normal lighting comes back.
- Quit from the menu with music playing: normal lighting comes back.
- Force quit with music playing, relaunch with the tool off: normal lighting comes back when the keyboard is found.
- Refuse the audio permission (or remove it in System Settings): the card should say "Can't hear audio", and the button should open the right page of System Settings.
- Leave the menu closed with music playing and check the app's CPU use in Activity Monitor against KeyBeat's.
- Not confirmed yet, from the brief: Fine-tune expands in place in the Stacked card. Try it and say if it feels right.
- Not confirmed yet, from the brief: a global shortcut to turn Keyboard Lights on and off. KeyBeat has none, and none was added. Say if you want one.
- Not confirmed yet, from the brief: Mode and Colours in Settings as well as the menu. That is for step 6.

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
