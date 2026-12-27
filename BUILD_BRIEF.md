# Build brief: Deskhand

One macOS menu bar app that combines KeyBeat, ScreenResize and Unplug.

For Claude Code, running on Deiondrick's Mac. Read this whole file before writing code.

Written 2026-12-27 from a planning chat that read all three repos and mocked up every screen in Figma. Nothing has been built yet.

## 1. Goal

Combine three existing macOS menu bar apps into one app with one menu bar icon and three tools:

| Tool in the new app | Comes from | What it does |
|---|---|---|
| Displays | Unplug | Soft-disconnects external displays, or mirrors them as a fallback |
| Windows | ScreenResize | Resizes the focused window to preset, favorite or custom sizes |
| Keyboard Lights | KeyBeat | Makes a Keychron keyboard's RGB react to system audio |

| Item | Value |
|---|---|
| App name | Deskhand |
| Bundle identifier | `com.deiondrickroberts.Deskhand` |
| Local folder | `/Users/deiondrickroberts/Documents/Development/Deskhand` |
| GitHub repo | https://github.com/drobe005/Deskhand.git |
| Notion page | https://app.notion.com/p/443d27ac27f480958532c30aab605db9 |

macOS ties permissions to the bundle identifier, so do not change it after the first signed build.

## 2. Sources

| Repo | Local folder | Notes |
|---|---|---|
| `drobe005/Screen-Resize-App` | `~/Documents/Development/Screen Scaling Tool` | Xcode project, SwiftUI, about 4,300 lines, unit tests, release scripts, its own `CLAUDE.md` |
| `drobe005/keybeat` | `~/Documents/Development/KeyBeat` | 8 Swift files, about 1,240 lines, built with `swiftc` via `build.sh`, no Xcode project |
| `drobe005/Unplug` | `~/Documents/Development/Unplug` | One file, `main.swift`, 332 lines, AppKit `NSMenu`, built with `swiftc` |

Do not modify these three repos or folders. Copy code out of them.

## 3. Setup

Deiondrick created the local folder and the GitHub repo. Their locations are in section 1.

1. Confirm the folder is a clone of the repo, or connect the two.
2. Commit this brief as the first commit and push it.

Build output must live outside `~/Documents`, because iCloud sync stamps file attributes that make `codesign` fail. ScreenResize already solves this by sending DerivedData to `~/Library/Developer/Xcode/DerivedData`. Keep that. Do not "fix" it with `xattr -cr`.

## 4. Design reference

Figma board, 36 screens: https://www.figma.com/design/KoJGHHPimI1C5uvi82A9Ql/Untitled?node-id=7-20

| Section | Screens |
|---|---|
| 1. Menu, Stacked layout | Collapsed, all cards open, Windows all sizes, Keyboard Lights fine-tune, display released, dark mode |
| 2. Menu, Tabbed layout | Displays tab, Displays released, Windows tab, Lights tab, dark mode |
| 3. Displays states | No external displays, disconnect unavailable, mirroring on, two alerts |
| 4. Windows states | Needs permission, no target window, partly resized, rejected, larger than the display |
| 5. Keyboard Lights states | Off, keyboard not found, audio access denied, no music playing, Visualizer not supported |
| 6. Menu bar icon | Idle, menu open, display released |
| 7. First run | Welcome and permissions, choose a layout |
| 8. Settings | General, Displays, Windows, Keyboard Lights, Shortcuts |

The mockups use Inter and hand-drawn controls. In the app, use the system font and native SwiftUI controls. Match layout, content and states, not pixels. Sample content in the mockups ("Studio Display", "Figma", the `⌃⌥1` to `⌃⌥3` shortcuts) is placeholder.

## 5. Decisions already made

- **One app, one status item.** `LSUIElement` stays true. No Dock icon in normal use.
- **Two menu layouts, user's choice.** Stacked (three cards) and Tabbed (segmented control). The setting lives in Settings, General. Default is Stacked, opening collapsed.
- **Both layouts render the same three tool views.** The layout only changes the container. Do not write the tool UI twice.
- **Each tool can be turned off** in Settings, General. Off means hidden from the menu and not running: no hotkeys registered, no audio tap, no HID connection.
- **Permissions are requested per tool, on first use.** Displays needs none. Windows needs Accessibility. Keyboard Lights needs system audio capture.
- **ScreenResize is the base.** Keep its Xcode project, `ScreenResizeCore`, tests, scripts and conventions. Rename the targets to Deskhand.
- **No Mac App Store.** Accessibility cannot run in the App Sandbox, and Unplug uses a private API. Distribution is Developer ID plus notarization.

Not confirmed yet. The planning chat added these and the mockups show them. Build them as drawn unless Deiondrick says otherwise, and point each one out to him when it is ready to try:

- Stacked cards expand in place. "All sizes and custom" and "Fine-tune" open inside their card.
- First run is two steps, and the second asks for the layout.
- A global shortcut to turn Keyboard Lights on or off. KeyBeat has none today.
- Mode and Visualizer colours appear in Settings as well as in the menu.

## 6. Target structure

Keep ScreenResize's split between a testable core and a thin app target, and give each tool its own module folder.

```
App/                      SwiftUI app shell, status item, both menu layouts, Settings, onboarding
Core/Windows/             today's ScreenResizeCore, unchanged in behavior
Core/Displays/            Unplug's Display, Displays, DisplayControl, Store
Core/KeyboardLights/      KeyBeat's AudioTap, Analyzer, Keyboard, KeyLayout, BarTheme, Engine
Core/Shared/              preferences, login item, lifecycle, logging
Tests/
scripts/
```

Each tool exposes one `ObservableObject` model that the menu views read. `MenuBarModel` is the pattern to follow.

## 7. Known problems to fix during the merge

These were found by reading the code. Fix them, do not carry them over.

1. **Hotkey clash.** Unplug installs a Carbon handler for every `kEventHotKeyPressed` event and calls `toggleAll()` without checking the hotkey ID. ScreenResize's `KeyboardShortcuts` package also uses Carbon hotkeys. In one process, a favorite-size shortcut could disconnect the displays. Drop Unplug's Carbon code and register `⌃⌥⌘D` through `KeyboardShortcuts` as a named shortcut with that default.
2. **Shutdown order.** KeyBeat traps `SIGTERM`, `SIGINT` and `SIGHUP`, restores the keyboard, then calls `exit(0)`. That skips `applicationWillTerminate`, where Unplug reconnects displays. Build one shutdown path that runs both: restore keyboard lighting, reconnect displays, stop mirroring. Call it from the signal handlers and from `applicationWillTerminate`.
3. **Launch recovery.** Unplug reconnects displays at launch in case the last run crashed. KeyBeat keeps a crash-safe copy of the keyboard's lighting in preferences and restores it. Keep both, and run them before any tool starts.
4. **Preference key collisions.** KeyBeat uses bare `UserDefaults` keys: `enabled`, `mode`, `sensitivity`, `maxBrightness`, `idleBrightness`, `theme`, `smoothness`, `restoreWhenQuiet`, `debug`, `debugSilent`. Namespace every key per tool, for example `lights.enabled`. ScreenResize's `PreferencesStore` takes an injected `UserDefaults`, so follow that pattern.
5. **Unplug's UI is AppKit.** Rebuild its menu as a SwiftUI view. Keep `DisplayControl` and the display model as they are. Keep the dynamic `dlopen` lookup of `SLSConfigureDisplayEnabled` and the mirror fallback when the symbol is missing.
6. **Activation policy.** Any window (Settings, onboarding, alerts) must go through `ActivationPolicyCoordinator`. Unplug's `NSAlert` currently calls `NSApp.activate` directly.
7. **Signing and permissions.** ScreenResize Debug builds are ad hoc signed, so the Accessibility grant is lost on every rebuild. KeyBeat's `build.sh` already signs with the Apple Development certificate so its audio permission survives. Sign Debug builds with a stable identity from the first commit. The new bundle identifier means both permissions are granted once more.
8. **Concurrency style.** KeyBeat uses `MainActor.assumeIsolated` and timers on the main run loop. ScreenResize is stricter. Keep the audio and HID work off the main thread and check the merged app under the project's Swift concurrency settings.
9. **Info.plist.** Add `NSAudioCaptureUsageDescription`. Minimum macOS becomes 14.2, because KeyBeat's Core Audio process tap needs it.

## 8. Rules carried over from ScreenResize

`Screen-Resize-App/CLAUDE.md` is the standard for the whole project. Read it. The main points:

- Build and test from the CLI with the scripts. Never from the Xcode GUI.
- Window sizes are in points. No pixel type and no pixel conversion anywhere.
- Every resize is read back and reported as exact, partial or rejected. Never a silent failure.
- Resolution presets live only in `ResolutionCatalog`. No resolution literals in UI code. `scripts/check-ui-literals.sh` enforces this and must keep passing.
- Geometry math is pure and unit tested. The Accessibility layer sits behind a protocol with a mock.
- One third-party dependency, `KeyboardShortcuts`, imported only in the app target.
- The project file is hand-written. There is no XcodeGen.

Apply the same shape to the other two tools: put display control and keyboard HID behind protocols so the models can be tested with mocks.

## 9. Build order

Work in small commits. Build and run the tests after each step.

1. **Project.** Copy ScreenResize into the Deskhand folder. Confirm it builds and its tests pass before changing anything.
2. **Shell.** One status item. A settings value for layout. Stacked and Tabbed containers that show the existing Windows view and two placeholders.
3. **Displays.** Port Unplug's logic into `Core/Displays` behind a protocol. SwiftUI view. Shortcut through `KeyboardShortcuts`. Released state changes the status icon.
4. **Keyboard Lights.** Port KeyBeat's engine into `Core/KeyboardLights`. SwiftUI view from `ControlPanel`. Namespaced preferences.
5. **Lifecycle.** Shared shutdown and launch recovery. Per-tool on and off.
6. **Settings.** Five tabs as in Figma section 8.
7. **First run.** Extend ScreenResize's onboarding to the two steps in Figma section 7.
8. **States.** Walk Figma sections 3 to 5 and confirm every state is reachable.
9. **Release.** Update the signing and notarization scripts for the new name and bundle identifier.

## 10. Testing that needs Deiondrick

These cannot be verified by unit tests. Ask him to check each one on his Mac and report back.

- Accessibility permission flow for Windows, including losing and regaining it.
- System audio permission flow for Keyboard Lights.
- Disconnect and reconnect with a real external monitor, including with the laptop lid closed.
- All four lighting modes on the Keychron K2 HE over USB, and the fallback when it is on Bluetooth.
- Quit, force quit, logout and sleep or wake: displays come back and keyboard lighting is restored every time.
- Every global shortcut, with all three tools on, to confirm no shortcut triggers the wrong tool.

KeyBeat's `PROGRESS.md` lists open items that were never tested: start at login, colour themes by eye, sleep and wake, switching audio output mid-song, switching the keyboard to Bluetooth. Carry them over.

## 11. Where things live

- **This file and code decisions:** the new repo. Keep a `PROGRESS.md` in the KeyBeat style, newest entry first.
- **Visual design:** the Figma board above.
- **Project hub:** the Notion page in section 1, which links everything.
- **Design and planning changes:** made in the planning chat, then written back into this file before Claude Code acts on them.
