import KeyboardShortcuts
import SwiftUI
import ScreenResizeCore

/// Every global shortcut in one place, in the order of Figma 8.5: Displays,
/// Windows, Keyboard Lights.
///
/// The recorders are `ShortcutRecorder`, this app's own. See that file for why
/// the package's recorder is not used.
struct ShortcutsSettingsView: View {

    @EnvironmentObject private var model: MenuBarModel
    @EnvironmentObject private var shell: ShellModel
    @StateObject private var holder = RecordingHolder()

    var body: some View {
        let recording = holder.recording(shell: shell)
        SettingsPage {
            SettingsGroup(title: Tool.displays.title) {
                row(.toggleDisplays, ShortcutTitles.toggleDisplays, recording: recording)
            }

            SettingsGroup(title: Tool.windows.title) {
                ForEach(Array(KeyboardShortcuts.Name.favoriteSlots.enumerated()), id: \.offset) {
                    slot, name in
                    row(name, ShortcutTitles.favorite(slot), subtitle: assignment(for: slot),
                        recording: recording)
                    SettingsDivider()
                }
                row(.quickPicker, ShortcutTitles.quickPicker,
                    subtitle: "Shows favorites and presets as numbered tiles", recording: recording)
            }

            SettingsGroup(
                title: Tool.keyboardLights.title,
                footer: "Shortcuts work from any app. Each one can only be assigned once. "
                    + "A shortcut does nothing while its tool is turned off in General. "
                    + "While recording, press Escape to cancel or Delete to remove."
            ) {
                row(.toggleKeyboardLights, ShortcutTitles.toggleKeyboardLights, recording: recording)
            }
        }
        .onDisappear { recording.stop() }
    }

    private func row(
        _ name: KeyboardShortcuts.Name,
        _ title: String,
        subtitle: String? = nil,
        recording: ShortcutRecording
    ) -> some View {
        SettingsRow(title: title, subtitle: subtitle) {
            ShortcutRecorder(name: name, title: title, recording: recording)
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

/// The words for each shortcut, used in its row and in "already used for".
enum ShortcutTitles {
    static let toggleDisplays = "Disconnect or reconnect all displays"
    static let quickPicker = "Open Quick Picker"
    static let toggleKeyboardLights = "Turn keyboard lights on or off"
    static func favorite(_ slot: Int) -> String { "Favorite size \(slot + 1)" }

    static var all: [(name: KeyboardShortcuts.Name, title: String)] {
        [(.toggleDisplays, toggleDisplays)]
            + KeyboardShortcuts.Name.favoriteSlots.enumerated().map { ($0.element, favorite($0.offset)) }
            + [(.quickPicker, quickPicker), (.toggleKeyboardLights, toggleKeyboardLights)]
    }
}

/// Keeps one `ShortcutRecording` alive for the tab. It is made on first use
/// because it needs the shell, which arrives through the environment.
@MainActor
private final class RecordingHolder: ObservableObject {
    private var made: ShortcutRecording?

    func recording(shell: ShellModel) -> ShortcutRecording {
        if let made { return made }
        let new = ShortcutRecording(titles: ShortcutTitles.all) { [weak shell] in
            guard let shell else { return }
            HotkeyBinder.applyToolState(disabled: shell.disabledTools)
        }
        made = new
        return new
    }
}
