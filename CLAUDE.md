# Deskhand

A macOS menu bar app with three tools: Displays, Windows and Keyboard Lights. It grew out of
ScreenResize, and the Xcode project, targets, folders and module names still say ScreenResize.
Only the built product (`Deskhand.app`) and its bundle identifier are renamed.

## Build and test

Always from the CLI. Never from the Xcode GUI.

```bash
./scripts/build.sh
```

```bash
./scripts/test.sh
```

Both wrap `xcodebuild`. `build.sh` takes an optional configuration argument
(`Debug` by default, e.g. `./scripts/build.sh Release`). `test.sh` takes an
optional `-only-testing:` filter (e.g. `./scripts/test.sh ScreenResizeTests/GeometryTests`).

### DerivedData lives outside the repo

Build output goes to `~/Library/Developer/Xcode/DerivedData/Deskhand`, not into
the working tree. This is not a style choice. The repo sits under `~/Documents`,
which iCloud's "Desktop & Documents Folders" sync manages through a file provider.
That provider stamps `com.apple.FinderInfo` and `com.apple.fileprovider.fpfs#P` onto
everything written there, and `codesign` refuses to sign a bundle carrying them:

```
resource fork, Finder information, or similar detritus not allowed
```

Building inside the synced tree therefore fails at the code-signing step every time.
Override the location with `SCREENRESIZE_DERIVED_DATA` if needed. Do not "fix" a
recurrence of this error with `xattr -cr` — that treats the symptom and it will come
back on the next build.

### Accessibility permission follows the signing certificate

Anything that touches windows needs the app to be allowed under
System Settings > Privacy & Security. The app is `Deskhand.app`, bundle identifier
`com.deiondrickroberts.Deskhand`. Do not change the identifier.

Debug builds are signed with the **Apple Development** certificate in the login keychain
(`CODE_SIGN_IDENTITY = "Apple Development"`, team `S77K343D39`, manual signing, no profile).
Measured on a Debug build:

```
$ codesign -d -r- Deskhand.app
designated => identifier "com.deiondrickroberts.Deskhand" and anchor apple generic
              and certificate leaf[subject.CN] = "Apple Development: …"
```

That requirement names the identifier and the certificate, not a code hash, so **the grant
survives rebuilds**. Do not go back to ad-hoc signing (`"-"`): its requirement is a bare
cdhash, every build gets a new one, and the grant is silently lost each time while the
entry still sits in the list.

If a build that worked starts returning `WindowManagerError.permissionDenied` or
`kAXErrorAPIDisabled` (-25211), check the signature first with the command above.

#### Granting it on macOS 27

The pane is called **System & App Protection Override**, not Accessibility, and asking for
access no longer adds the app to the list. After the app asks, it waits under the list's
**+** button as "Recently Requested". The user picks it there, chooses "Override System
Protections" (the app resizes windows of any app, so the per-app choice is not enough),
confirms each item on the warning sheet, and allows it. Older macOS shows a plain switch.

#### Reset

```bash
tccutil reset Accessibility com.deiondrickroberts.Deskhand
```

Then quit and relaunch: a running copy will not ask macOS again. The welcome window comes
back by itself when access that was once granted is lost, and closes itself once it is
granted again. Closing it by hand stops the reminder until access is granted and lost again
(`FirstRunModel`).

### Release

```bash
./scripts/build-and-notarize.sh
```

Runs the tests, builds Release, signs with Developer ID and the hardened runtime, makes
`Deskhand-<version>.dmg` in `~/Library/Developer/Xcode/DerivedData/Deskhand/dist`, sends it
to Apple's notary service and staples the ticket. `--skip-notarize` stops after the signed
DMG, for a local check only. `./scripts/release.sh v0.1.0 "notes"` does all of it and then
publishes a GitHub release; the tag must match `MARKETING_VERSION`.

Settings shared by these scripts are in `scripts/release-config.sh`. Notarization reads a
notarytool keychain profile, `Deskhand-Notarization`, so no Apple ID or password is in the
repo. Create it once:

```bash
xcrun notarytool store-credentials Deskhand-Notarization --team-id S77K343D39
```

The Release build is signed with a different certificate than Debug, so macOS treats it as
a different app for Accessibility: it has to be allowed again. In the scheme, the test
bundle is not built for Running, because it cannot compile in Release (`@testable import`).

---

## Stack

- Swift 5.9+
- SwiftUI. `MenuBarExtra` is the primary scene and the only one visible in normal
  use. Two others exist: a `Window` shown once on first run and again if
  Accessibility access is lost, and a standard `Settings` scene. Because the app is `LSUIElement`,
  any such window must go through `ActivationPolicyCoordinator` rather than setting
  `NSApp.setActivationPolicy` directly, or windows bury each other
- Minimum deployment target: macOS 14.2 (the Keyboard Lights audio tap needs it)
- Window control via the Accessibility API (`AXUIElement`)
- Built and tested exclusively from the command line with `xcodebuild`

## Hard constraints

These are properties of the platform, not preferences. Do not design around
them being negotiable.

### 1. No sandbox, therefore no Mac App Store

The Accessibility API cannot run inside the App Sandbox. `com.apple.security.app-sandbox`
must be off. This app can never ship on the Mac App Store.

Distribution is:
- Developer ID signing
- Notarization via Apple's notary service
- Shipped as a DMG

Do not add sandbox entitlements. Do not add App Store build configurations,
receipt validation, or StoreKit.

### 2. Everything is points

The AX API sets window size in **points**, not pixels. On a 2x Retina display,
3840x2160 pixels equals 1920x1080 points.

**Presets are point values, applied as-is.** A `1920x1080` preset produces a
window measuring 1920x1080 points on a 1x and a 2x display alike, so it looks the
same size to the user regardless of pixel density. The display's backing scale
factor is deliberately not consulted when sizing.

This was decided the hard way. Treating presets as physical pixels and dividing
by the scale factor is defensible — it makes a screen recording of the window
come out at exactly the preset's dimensions — but on a 2x display it halves the
apparent size of every window, and a `1920x1080` pick produced a window barely
half the screen. The surprise outweighed the precision.

Rules:
- There is **no pixel type and no pixel/point conversion anywhere**. Nothing in
  the codebase is measured in physical pixels, so nothing needs converting. Do
  not reintroduce one without changing this section first.
- Names still carry the unit (`widthInPoints`, `xInPoints`). Never a bare
  `width`/`height`/`size` on any API that crosses a layer.
- `DisplayGeometry.backingScaleFactor` exists only to *display* "2x display" in
  the menu header. It must not influence any sizing math.
- The two coordinate spaces (`AXPointOrigin` top-left, `AppKitPointOrigin`
  bottom-left) remain distinct types, and that distinction is still load-bearing.

### 3. Every resize must be verified

Many windows reject resize requests:
- Fixed-size windows
- Some Electron apps
- Windows in a full-screen space
- Windows that snap to their own minimum or maximum size

After **every** size write, read the frame back from the AX element and compare
against what was requested. Never assume a write succeeded. Never report success
from the return value of the write alone.

The result of a resize is a three-state outcome, not a boolean:
- exact — the readback matches the request
- partial — the window resized but not to the requested size (report both values)
- rejected — the window did not change, or the AX call errored

The UI must surface partial and rejected outcomes to the user. Silent failure is
the single worst bug this app can have.

### 4. Oversized resolutions are handled explicitly

A requested resolution larger than the target display must be detected and
handled by our own code, with an explicit decision surfaced to the user. It must
never be left to the OS to clamp silently.

Oversized presets are **not disabled** — on a 1800pt-wide display most of the
catalog exceeds the screen, and a menu of greyed-out rows would be useless. They
are reduced to fit and labelled `— fills this display` *before* the click, which
is the explicit surfacing this constraint requires. A clamp that was **not**
announced that way (because the window moved to a smaller display after the menu
opened) still raises a banner afterwards.

The geometry layer must be able to answer, before any AX write: does this
resolution fit on this display, and if not, by how much.

## Code rules

### Resolution presets live in a single data model

One source of truth for every preset (`ResolutionCatalog.all` — a flat list,
ordered largest first, holding dimensions and an optional label). UI code reads
from it and does no sorting or grouping of its own. **Never hardcode a resolution in UI code** — no `1920`, `1080`,
`16:9` literal in any view.

This is enforced mechanically, not by review. `scripts/check-ui-literals.sh` scans
the `ScreenResize/` app target for resolution-shaped numbers and runs as the first
step of `scripts/test.sh`. Comments are stripped before scanning; string literals
are not, because a hardcoded `"1920x1080"` in a view is exactly the violation.

If it flags a legitimate layout number, name the constant rather than widening the
script's exclusions.

### All geometry math is pure

Every calculation — aspect ratio fitting, point/pixel conversion, centering,
display-bounds fitting, oversize detection — lives in pure, dependency-free
functions with no reference to `AXUIElement`, `NSScreen`, or any app state.
They take their inputs as parameters and return values. This makes them unit
testable without real windows.

If a piece of math needs a screen, the screen's relevant numbers are passed in
as a plain value type.

### The Accessibility layer sits behind a protocol

All AX access goes through a protocol (e.g. `WindowController`). Concrete
`AXUIElement` implementation on one side, a mock on the other. Tests never touch
the real AX API, and never require Accessibility permission to run.

Permission checking (`AXIsProcessTrustedWithOptions`) is part of that protocol's
surface, not scattered through the app.

### Dependencies

No third-party dependencies, with one exception:

- `KeyboardShortcuts` by Sindre Sorhus — added in the hotkeys phase, pinned
  `upToNextMajorVersion` from 3.0.1 (resolves to 3.0.1 as of this writing).
  It stores shortcuts and registers the hotkeys. **Its `Recorder` control is not
  used.** On macOS 27 that control takes focus, shows a text caret and types the
  keys in as text instead of recording them, for real and simulated key presses
  alike (seen 2026-12-29, package 3.0.1; 1.x failed the same way on older
  systems). `ScreenResize/Settings/ShortcutRecorder.swift` is this app's own
  recorder: a button and one key monitor, no text field. Do not bring the
  package's `Recorder` back without trying it in the real Settings window. It is wired into the
  hand-written `project.pbxproj` by hand: `XCRemoteSwiftPackageReference`,
  `XCSwiftPackageProductDependency`, the project's `packageReferences`, the app
  target's `packageProductDependencies`, and a `PBXBuildFile` carrying a
  `productRef` in the Frameworks phase. There is no XcodeGen or Homebrew here, so
  any change to it is also by hand.

  **It is imported only in the app target.** `ScreenResizeCore` has no dependency
  on it, and the test bundle does not link it. Hotkeys address favorites by
  position through `FavoriteSlot`, so the slot logic is unit tested without the
  package present. Keep it that way: the moment Core imports it, every test needs
  a network-resolved dependency to run.

Nothing else. No Sparkle, no logging frameworks, no Snapshot/Quick/Nimble.
XCTest only.
