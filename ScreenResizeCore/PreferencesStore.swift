import Foundation

/// Every persisted preference, and the only place that knows a defaults key.
///
/// **Where this writes:** `~/Library/Preferences/com.deiondrickroberts.ScreenResize.plist`.
/// Note that this is the real Preferences directory, not `~/Library/Containers/…`:
/// the app is unsandboxed by necessity, because the Accessibility API cannot run
/// inside the App Sandbox. See CLAUDE.md, hard constraint 1.
///
/// **Why UserDefaults:** the data is small, non-secret, key-value shaped and
/// machine-specific. The system handles atomic writes and caching, and the
/// values survive app updates and moving the bundle.
///
/// **Deliberately not used:** a JSON file in Application Support would mean
/// hand-rolling atomic writes, corruption recovery and migration for no benefit
/// at this size; the Keychain is for secrets and none of this is one; and
/// iCloud syncing would be actively wrong, since hotkeys collide differently per
/// machine and a size that fits one display may not fit another.
///
/// **Deliberately not stored here:** launch-at-login lives in `SMAppService`, and
/// hotkey bindings live in `KeyboardShortcuts`. Mirroring system state into
/// defaults creates two sources of truth that disagree the moment the user
/// changes one of them somewhere else.
///
/// Safe to use from any thread: the only state is a `UserDefaults`, which is.
public final class PreferencesStore: @unchecked Sendable {

    private enum Key {
        static let favoriteResolutionIDs = "ScreenResize.favoriteResolutionIDs"
        static let customSizes = "ScreenResize.customSizes"
        static let hiddenPresetResolutionIDs = "ScreenResize.hiddenPresetResolutionIDs"
        // Keys for the menu container, shared by every tool.
        static let menuLayout = "shell.menuLayout"
        static let menuOpensCollapsed = "shell.menuOpensCollapsed"
        static let selectedTool = "shell.selectedTool"
        static let disabledTools = "shell.disabledTools"
        static let firstRunCompleted = "shell.firstRunCompleted"
        static let accessibilityWasGranted = "windows.accessibilityWasGranted"
        // Displays tool.
        static let releasedDisplays = "displays.released"
        // Keyboard Lights tool. KeyBeat used these names bare ("enabled",
        // "mode", …), which is only safe in an app with nothing else in it.
        static let lightsEnabled = "lights.enabled"
        static let lightsMode = "lights.mode"
        static let lightsTheme = "lights.theme"
        static let lightsSmoothness = "lights.smoothness"
        static let lightsSensitivity = "lights.sensitivity"
        static let lightsMaxBrightness = "lights.maxBrightness"
        static let lightsIdleBrightness = "lights.idleBrightness"
        static let lightsRestoresWhenQuiet = "lights.restoreWhenQuiet"
        static let lightsDebug = "lights.debug"
        static let lightsDebugSilent = "lights.debugSilent"
        static let lightsOriginalLighting = "lights.originalLighting"
        static let lightsOriginalPerKeyPackets = "lights.originalPerKeyPackets"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Starred resolution IDs, in the order they were starred.
    ///
    /// Order is meaningful and must be preserved: hotkey slots address favorites
    /// by position, so re-sorting this would silently repoint a user's shortcuts.
    public var favoriteResolutionIDs: [String] {
        get { defaults.stringArray(forKey: Key.favoriteResolutionIDs) ?? [] }
        set { defaults.set(newValue, forKey: Key.favoriteResolutionIDs) }
    }

    /// User-defined sizes, in the order they were added.
    ///
    /// Encoded as JSON rather than a plist array of dictionaries so the shape is
    /// owned by `Codable` and a future field addition does not need a manual
    /// migration. A value that fails to decode yields an empty list rather than
    /// crashing on launch.
    public var customSizes: [CustomSize] {
        get {
            guard let data = defaults.data(forKey: Key.customSizes) else { return [] }
            return (try? JSONDecoder().decode([CustomSize].self, from: data)) ?? []
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults.set(data, forKey: Key.customSizes)
        }
    }

    /// Built-in preset IDs the user has chosen to hide from the menu.
    ///
    /// Order carries no meaning here, unlike favorites — presets are always
    /// shown in `ResolutionCatalog.all`'s order, this is purely a hide-list.
    public var hiddenPresetResolutionIDs: [String] {
        get { defaults.stringArray(forKey: Key.hiddenPresetResolutionIDs) ?? [] }
        set { defaults.set(newValue, forKey: Key.hiddenPresetResolutionIDs) }
    }

    // MARK: - Menu container

    /// Stacked or Tabbed. Stacked when unset or unreadable.
    public var menuLayout: MenuLayout {
        get { defaults.string(forKey: Key.menuLayout).flatMap(MenuLayout.init(rawValue:)) ?? .stacked }
        set { defaults.set(newValue.rawValue, forKey: Key.menuLayout) }
    }

    /// Whether the Stacked layout opens with every card collapsed. True when unset.
    public var menuOpensCollapsed: Bool {
        get { defaults.object(forKey: Key.menuOpensCollapsed) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.menuOpensCollapsed) }
    }

    /// The tab last shown in the Tabbed layout. The first tool when unset or
    /// unreadable.
    public var selectedTool: Tool {
        get { defaults.string(forKey: Key.selectedTool).flatMap(Tool.init(rawValue:)) ?? Tool.allCases[0] }
        set { defaults.set(newValue.rawValue, forKey: Key.selectedTool) }
    }

    /// Tools turned off in Settings. Stored as the ones that are off, so a
    /// tool added later starts on.
    public var disabledTools: Set<Tool> {
        get {
            let raw = defaults.stringArray(forKey: Key.disabledTools) ?? []
            return Set(raw.compactMap(Tool.init(rawValue:)))
        }
        set { defaults.set(newValue.map(\.rawValue).sorted(), forKey: Key.disabledTools) }
    }

    /// True once the welcome window has been finished or closed.
    public var hasCompletedFirstRun: Bool {
        get { defaults.bool(forKey: Key.firstRunCompleted) }
        set { defaults.set(newValue, forKey: Key.firstRunCompleted) }
    }

    /// True while Accessibility access has been seen granted and its loss has
    /// not yet been shown to the user. Lets "lost access" be told apart from
    /// "never granted".
    public var accessibilityWasGranted: Bool {
        get { defaults.bool(forKey: Key.accessibilityWasGranted) }
        set { defaults.set(newValue, forKey: Key.accessibilityWasGranted) }
    }

    // MARK: - Displays

    /// Displays this app turned off, as display ID to name.
    ///
    /// Persisted so that a crash with a display off can be undone at the next
    /// launch: a disabled display is no longer in the system's online list, so
    /// this is the only record that it exists.
    public var releasedDisplays: [UInt32: String] {
        get {
            let raw = defaults.dictionary(forKey: Key.releasedDisplays) as? [String: String] ?? [:]
            return Dictionary(uniqueKeysWithValues: raw.compactMap { key, name in
                UInt32(key).map { ($0, name) }
            })
        }
        set {
            let raw = Dictionary(uniqueKeysWithValues: newValue.map { (String($0.key), $0.value) })
            defaults.set(raw, forKey: Key.releasedDisplays)
        }
    }

    // MARK: - Keyboard Lights

    /// Off until the user turns it on, because turning it on is what makes
    /// macOS ask for audio permission. (KeyBeat started on.)
    public var lightsEnabled: Bool {
        get { defaults.object(forKey: Key.lightsEnabled) as? Bool ?? false }
        set { defaults.set(newValue, forKey: Key.lightsEnabled) }
    }

    public var lightsMode: LightMode {
        get { defaults.string(forKey: Key.lightsMode).flatMap(LightMode.init(rawValue:)) ?? .pulse }
        set { defaults.set(newValue.rawValue, forKey: Key.lightsMode) }
    }

    public var lightsTheme: BarTheme {
        get { defaults.string(forKey: Key.lightsTheme).flatMap(BarTheme.init(rawValue:)) ?? .classic }
        set { defaults.set(newValue.rawValue, forKey: Key.lightsTheme) }
    }

    public var lightsSmoothness: Double {
        get { defaults.object(forKey: Key.lightsSmoothness) as? Double ?? 0.35 }
        set { defaults.set(newValue, forKey: Key.lightsSmoothness) }
    }

    public var lightsSensitivity: Double {
        get { defaults.object(forKey: Key.lightsSensitivity) as? Double ?? 0.6 }
        set { defaults.set(newValue, forKey: Key.lightsSensitivity) }
    }

    public var lightsMaxBrightness: Double {
        get { defaults.object(forKey: Key.lightsMaxBrightness) as? Double ?? 1.0 }
        set { defaults.set(newValue, forKey: Key.lightsMaxBrightness) }
    }

    public var lightsIdleBrightness: Double {
        get { defaults.object(forKey: Key.lightsIdleBrightness) as? Double ?? 0.12 }
        set { defaults.set(newValue, forKey: Key.lightsIdleBrightness) }
    }

    public var lightsRestoresWhenQuiet: Bool {
        get { defaults.object(forKey: Key.lightsRestoresWhenQuiet) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.lightsRestoresWhenQuiet) }
    }

    /// Testing aid, set by hand with `defaults write`: log levels as they arrive.
    public var lightsDebug: Bool { defaults.bool(forKey: Key.lightsDebug) }

    /// Testing aid, set by hand with `defaults write`: pretend nothing is playing.
    public var lightsDebugSilent: Bool { defaults.bool(forKey: Key.lightsDebugSilent) }

    /// Crash-safe copy of the keyboard's own lighting, as five bytes:
    /// brightness, effect, speed, hue, saturation. Written the moment the app
    /// first changes the keyboard and cleared when it puts the lighting back,
    /// so a value here at launch means the last run died mid-show.
    public var savedKeyboardLighting: [UInt8]? {
        get {
            guard let raw = defaults.array(forKey: Key.lightsOriginalLighting) as? [Int],
                  raw.count == 5 else { return nil }
            return raw.map { UInt8(clamping: $0) }
        }
        set {
            if let newValue {
                defaults.set(newValue.map(Int.init), forKey: Key.lightsOriginalLighting)
            } else {
                defaults.removeObject(forKey: Key.lightsOriginalLighting)
            }
        }
    }

    /// Crash-safe copy of the commands that put the per-key settings back.
    public var savedKeyboardPerKeyPackets: [[UInt8]]? {
        get {
            guard let raw = defaults.array(forKey: Key.lightsOriginalPerKeyPackets) as? [[Int]],
                  !raw.isEmpty else { return nil }
            return raw.map { $0.map { UInt8(clamping: $0) } }
        }
        set {
            if let newValue {
                defaults.set(newValue.map { $0.map(Int.init) }, forKey: Key.lightsOriginalPerKeyPackets)
            } else {
                defaults.removeObject(forKey: Key.lightsOriginalPerKeyPackets)
            }
        }
    }
}
