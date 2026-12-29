import AppKit
import Carbon.HIToolbox
import KeyboardShortcuts
import SwiftUI
import ScreenResizeCore

/// Records global shortcuts for the Shortcuts tab.
///
/// This replaces `KeyboardShortcuts.Recorder`. That control is a text field
/// which swallows key presses while it has focus. On macOS 27 it takes focus,
/// shows a caret, and then types the keys in as text: nothing is recorded. It
/// failed the same way for real key presses and simulated ones, in this app's
/// Settings window, on 2026-12-29.
///
/// Here there is no text field and no focus to win. A button starts recording,
/// and one app-wide key monitor takes the next key press. The package is still
/// used for what it does well: storing shortcuts and registering the hotkeys.
@MainActor
final class ShortcutRecording: ObservableObject {

    /// The shortcut being recorded, if any. Only one at a time.
    @Published private(set) var recording: KeyboardShortcuts.Name?
    /// Why the last key press was refused, and for which shortcut.
    @Published private(set) var problem: (name: KeyboardShortcuts.Name, text: String)?
    /// Bumped whenever a stored shortcut changes, so rows redraw.
    @Published private(set) var revision = 0

    /// Every shortcut the app has, with the words used to name it in a message.
    let titles: [(name: KeyboardShortcuts.Name, title: String)]
    /// Puts the hotkeys back as they should be once recording ends.
    private let restoreHotkeys: () -> Void
    private var monitor: Any?
    private var resignObserver: NSObjectProtocol?

    init(
        titles: [(name: KeyboardShortcuts.Name, title: String)],
        restoreHotkeys: @escaping () -> Void
    ) {
        self.titles = titles
        self.restoreHotkeys = restoreHotkeys
    }

    func shortcutText(for name: KeyboardShortcuts.Name) -> String? {
        KeyboardShortcuts.getShortcut(for: name)?.description
    }

    func toggle(_ name: KeyboardShortcuts.Name) {
        if recording == name {
            stop()
        } else {
            start(name)
        }
    }

    func clear(_ name: KeyboardShortcuts.Name) {
        if recording == name { stop() }
        KeyboardShortcuts.setShortcut(nil, for: name)
        problem = nil
        revision += 1
    }

    func stop() {
        guard recording != nil else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        recording = nil
        restoreHotkeys()
    }

    private func start(_ name: KeyboardShortcuts.Name) {
        stop()
        problem = nil
        recording = name
        // While recording, no hotkey may fire: pressing one that is already
        // assigned has to reach the recorder, not run its action.
        KeyboardShortcuts.disable(titles.map(\.name))

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            // Local monitors run on the main thread. Only plain values cross
            // into the main-actor call, never the event itself.
            let press = KeyPress(
                keyCode: Int(event.keyCode),
                modifiers: event.modifierFlags.intersection([.command, .option, .control, .shift]),
                isFunctionKey: event.specialKey?.isFunctionKey ?? false,
                shortcut: KeyboardShortcuts.Shortcut(event: event)
            )
            let swallow = MainActor.assumeIsolated { self.handle(press) }
            return swallow ? nil : event
        }
        // Leaving the app ends recording, so hotkeys are never left off.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    /// What the recorder needs from a key press.
    private struct KeyPress: Sendable {
        let keyCode: Int
        let modifiers: NSEvent.ModifierFlags
        let isFunctionKey: Bool
        let shortcut: KeyboardShortcuts.Shortcut?
    }

    /// Returns true to swallow the key press, which is always the case while
    /// recording.
    private func handle(_ press: KeyPress) -> Bool {
        guard let name = recording else { return false }
        let modifiers = press.modifiers

        if modifiers.isEmpty {
            switch press.keyCode {
            case kVK_Escape:
                problem = nil
                stop()
                return true
            case kVK_Delete, kVK_ForwardDelete:
                clear(name)
                return true
            default:
                break
            }
        }

        // Shift alone is not enough: it would take over ordinary typing.
        guard !modifiers.subtracting(.shift).isEmpty || press.isFunctionKey,
              let shortcut = press.shortcut
        else {
            problem = (name, "Hold Control, Option or Command with a key.")
            return true
        }

        if let other = titles.first(where: {
            $0.name != name && KeyboardShortcuts.getShortcut(for: $0.name) == shortcut
        }) {
            problem = (name, "\(shortcut) is already used for \(other.title).")
            return true
        }
        if shortcut.isTakenBySystem {
            problem = (name, "macOS already uses \(shortcut).")
            return true
        }

        KeyboardShortcuts.setShortcut(shortcut, for: name)
        problem = nil
        revision += 1
        stop()
        return true
    }
}

private extension NSEvent.SpecialKey {
    var isFunctionKey: Bool {
        let functionKeys: [NSEvent.SpecialKey] = [
            .f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10,
            .f11, .f12, .f13, .f14, .f15, .f16, .f17, .f18, .f19, .f20,
        ]
        return functionKeys.contains(self)
    }
}

/// One shortcut's control: its keys or "Record Shortcut", and a clear button.
struct ShortcutRecorder: View {

    let name: KeyboardShortcuts.Name
    let title: String
    @ObservedObject var recording: ShortcutRecording

    private enum Metrics {
        static let width: CGFloat = 150
        static let height: CGFloat = 24
    }

    var body: some View {
        let isRecording = recording.recording == name
        let shortcut = recording.shortcutText(for: name)

        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 4) {
                Button {
                    recording.toggle(name)
                } label: {
                    Text(isRecording ? "Press Shortcut" : (shortcut ?? "Record Shortcut"))
                        .font(.callout)
                        .foregroundStyle(
                            isRecording ? AnyShapeStyle(Color.accentColor)
                                : shortcut == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary)
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: Metrics.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    isRecording ? "Recording shortcut for \(title). Press Escape to cancel."
                        : shortcut.map { "Shortcut for \(title): \($0). Click to change." }
                            ?? "Record shortcut for \(title)"
                )

                if shortcut != nil && !isRecording {
                    Button {
                        recording.clear(name)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove shortcut for \(title)")
                }
            }
            .padding(.horizontal, 8)
            .frame(width: Metrics.width)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        isRecording ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.2)),
                        lineWidth: isRecording ? 2 : 1
                    )
            )

            if let problem = recording.problem, problem.name == name {
                Text(problem.text)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}
