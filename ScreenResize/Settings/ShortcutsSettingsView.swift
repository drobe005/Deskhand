import KeyboardShortcuts
import SwiftUI
import ScreenResizeCore

/// Every global shortcut in one place.
///
/// The recorders are fragile, and the arrangement here is the one known to
/// work. Three things were learned the hard way in ScreenResize:
/// - Never inside a `Form` or `List`: the recorder focuses but records nothing.
/// - Rows built by one `ForEach` must be structurally identical. Hide a
///   divider by opacity, never with an `if`.
/// - The five favorite recorders come first in the tab. A lone recorder placed
///   above them ignored every click and keystroke.
///
/// That last point is why Windows is the first group here, where the mockup
/// (Figma 8.5) puts Displays first.
struct ShortcutsSettingsView: View {

    @EnvironmentObject private var model: MenuBarModel

    var body: some View {
        SettingsPage {
            SettingsGroup(title: Tool.windows.title) {
                ForEach(Array(KeyboardShortcuts.Name.favoriteSlots.enumerated()), id: \.offset) {
                    slot, name in
                    SettingsDivider().opacity(slot == 0 ? 0 : 1)
                    SettingsRow(
                        title: "Favorite size \(slot + 1)",
                        subtitle: assignment(for: slot)
                    ) {
                        KeyboardShortcuts.Recorder(for: name)
                    }
                }
            }

            SettingsGroup {
                SettingsRow(
                    title: "Open Quick Picker",
                    subtitle: "Shows favorites and presets as numbered tiles"
                ) {
                    KeyboardShortcuts.Recorder(for: .quickPicker)
                }
            }

            SettingsGroup(title: Tool.displays.title) {
                SettingsRow(title: "Disconnect or reconnect all displays") {
                    KeyboardShortcuts.Recorder(for: .toggleDisplays)
                }
            }

            SettingsGroup(
                title: Tool.keyboardLights.title,
                footer: "Shortcuts work from any app. Each one can only be assigned once. "
                    + "A shortcut does nothing while its tool is turned off in General."
            ) {
                SettingsRow(title: "Turn keyboard lights on or off") {
                    KeyboardShortcuts.Recorder(for: .toggleKeyboardLights)
                }
            }
        }
    }

    /// What this slot currently points at, so a shortcut is never a mystery.
    private func assignment(for slot: Int) -> String {
        let favorites = model.favoriteResolutionIDs
        guard favorites.indices.contains(slot) else { return "Empty slot" }
        let id = favorites[slot]
        return model.allResolutions.first { $0.id == id }?.pointSize.displayText ?? id
    }
}
