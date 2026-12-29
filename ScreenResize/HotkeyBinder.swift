import Combine
import KeyboardShortcuts
import ScreenResizeCore
import SwiftUI

/// The five bindable shortcut names.
///
/// These are fixed at compile time because that is what `KeyboardShortcuts`
/// requires, while the favorites list is whatever the user has starred. The
/// bridge is position: a shortcut fires whatever currently occupies that slot.
/// The identifiers must match `FavoriteSlot.identifier(for:)`, which is covered
/// by a test in Core.
extension KeyboardShortcuts.Name {
    static let favorite1 = Self("favorite1")
    static let favorite2 = Self("favorite2")
    static let favorite3 = Self("favorite3")
    static let favorite4 = Self("favorite4")
    static let favorite5 = Self("favorite5")

    static let favoriteSlots: [Self] = [.favorite1, .favorite2, .favorite3, .favorite4, .favorite5]

    static let quickPicker = Self("quickPicker")

    /// Disconnects or reconnects every external display. Unplug's shortcut,
    /// kept as the starting value. Registered here rather than with Unplug's
    /// own Carbon handler, which reacted to every hotkey in the process and
    /// would have fired on a favorite-size shortcut too.
    static let toggleDisplays = Self(
        "toggleDisplays",
        initial: .init(.d, modifiers: [.control, .option, .command])
    )

    /// Turns the Keyboard Lights show on or off. No starting value: KeyBeat
    /// had no shortcut, so one exists only if the user records it.
    static let toggleKeyboardLights = Self("toggleKeyboardLights")
}

/// Shortcuts as text, for views that show one beside a control.
@MainActor
enum ShortcutHints {
    /// e.g. "⌃⌥⌘D", or nil when the user has cleared the shortcut.
    static var toggleDisplays: String? {
        KeyboardShortcuts.getShortcut(for: .toggleDisplays)?.description
    }
}

/// Routes global hotkeys to the tools.
@MainActor
final class HotkeyBinder {

    private let model: MenuBarModel
    private let quickPicker: QuickPickerController
    private let displays: DisplaysModel
    private let lights: KeyboardLightsModel
    private var isBound = false
    private var subscription: AnyCancellable?

    init(
        model: MenuBarModel,
        quickPicker: QuickPickerController,
        displays: DisplaysModel,
        lights: KeyboardLightsModel
    ) {
        self.model = model
        self.quickPicker = quickPicker
        self.displays = displays
        self.lights = lights
    }

    /// Registers every slot. Safe to call more than once.
    func bind() {
        guard !isBound else { return }
        isBound = true

        for (slot, name) in KeyboardShortcuts.Name.favoriteSlots.enumerated() {
            KeyboardShortcuts.onKeyUp(for: name) { [weak model] in
                // A hotkey fires with no menu open, so applyFavoriteSlot
                // refreshes before doing anything.
                model?.applyFavoriteSlot(slot)
            }
        }

        KeyboardShortcuts.onKeyUp(for: .quickPicker) { [weak quickPicker] in
            quickPicker?.toggle()
        }

        KeyboardShortcuts.onKeyUp(for: .toggleDisplays) { [weak displays] in
            displays?.toggleAll()
        }

        KeyboardShortcuts.onKeyUp(for: .toggleKeyboardLights) { [weak lights] in
            lights?.toggleEnabled()
        }
    }

    /// Keeps each tool's shortcuts registered only while the tool is on. A
    /// tool that is off has no hotkeys with the system at all.
    func follow(_ shell: ShellModel) {
        subscription = shell.$disabledTools.sink { disabled in
            Self.applyToolState(disabled: disabled)
        }
    }

    /// Registers the shortcuts of every tool that is on and unregisters the
    /// rest. Also called when shortcut recording ends, which turns them all
    /// off while it runs.
    static func applyToolState(disabled: Set<Tool>) {
        for tool in Tool.allCases {
            let names = shortcutNames(for: tool)
            if disabled.contains(tool) {
                KeyboardShortcuts.disable(names)
            } else {
                KeyboardShortcuts.enable(names)
            }
        }
    }

    private static func shortcutNames(for tool: Tool) -> [KeyboardShortcuts.Name] {
        switch tool {
        case .displays: return [.toggleDisplays]
        case .windows: return KeyboardShortcuts.Name.favoriteSlots + [.quickPicker]
        case .keyboardLights: return [.toggleKeyboardLights]
        }
    }
}
