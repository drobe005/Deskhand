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
public final class PreferencesStore {

    private enum Key {
        static let favoriteResolutionIDs = "ScreenResize.favoriteResolutionIDs"
        static let customSizes = "ScreenResize.customSizes"
        static let hiddenPresetResolutionIDs = "ScreenResize.hiddenPresetResolutionIDs"
        // Keys for the menu container, shared by every tool.
        static let menuLayout = "shell.menuLayout"
        static let menuOpensCollapsed = "shell.menuOpensCollapsed"
        static let selectedTool = "shell.selectedTool"
        // Displays tool.
        static let releasedDisplays = "displays.released"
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
}
