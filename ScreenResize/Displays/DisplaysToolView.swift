import SwiftUI
import ScreenResizeCore

/// The Displays tool's controls, rebuilt in SwiftUI from Unplug's AppKit menu.
///
/// One view for both layouts. The layout only changes two details, taken from
/// the mockups: Tabbed adds the large button (a Stacked card has that action in
/// its header) and uses a switch per display where Stacked uses a button.
struct DisplaysToolView: View {

    @EnvironmentObject private var model: DisplaysModel
    @Environment(\.menuLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Not while mirroring: by then the fallback is in use and the
            // card says so in its status line (Figma 3.3).
            if !model.isSoftDisconnectAvailable && !model.isMirroring {
                WarningBanner(
                    message: "Disconnecting is not available on this version of macOS. "
                        + "Mirroring still works."
                )
            }

            if model.externalDisplays.isEmpty && model.released.isEmpty {
                Text("Connect a monitor to disconnect or mirror it from here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                if layout == .tabbed {
                    Button {
                        model.toggleAll()
                    } label: {
                        HStack(spacing: 8) {
                            Text(model.toggleAllTitle)
                            if let shortcut = ShortcutHints.toggleDisplays {
                                Text(shortcut).opacity(0.7)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!model.canToggleAll)

                    Text("Displays")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                ForEach(model.displays) { display in
                    DisplayRow(name: display.name) {
                        if display.isBuiltin {
                            Text("Main").foregroundStyle(.secondary)
                        } else if model.isMirroring && layout == .stacked {
                            Button("Stop Mirroring") { model.setMirroring(false) }
                                .buttonStyle(.borderedProminent)
                        } else if !model.isSoftDisconnectAvailable && layout == .stacked {
                            // Disconnect is gone, so the row offers the
                            // fallback instead of a dead button (Figma 3.2).
                            Button("Mirror to Built-in") { model.setMirroring(true) }
                                .disabled(!model.canMirror)
                        } else {
                            connectionControl(
                                isConnected: true,
                                accessibilityName: display.name
                            ) { model.disconnect(displayID: display.id) }
                            .disabled(!model.isSoftDisconnectAvailable)
                        }
                    }
                }

                ForEach(model.released) { display in
                    DisplayRow(name: "\(display.name) (off)", isDimmed: true) {
                        connectionControl(
                            isConnected: false,
                            accessibilityName: display.name
                        ) { model.reconnect(displayID: display.id) }
                    }
                }

                // Without Disconnect, a Stacked row carries the mirroring
                // button itself, so the separate switch would say it twice.
                if model.isSoftDisconnectAvailable || layout == .tabbed {
                    Divider()

                    DisplayRow(name: "Mirror to Built-in (fallback)") {
                        Toggle("Mirror to Built-in (fallback)", isOn: Binding(
                            get: { model.isMirroring },
                            set: { model.setMirroring($0) }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                    }
                    .disabled(!model.canMirror)
                }

                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footnote: String {
        model.released.isEmpty
            ? "Changes last for this login session only."
            : "Windows and the cursor moved to the built-in screen. "
                + "Every display comes back when you quit or restart."
    }

    /// A switch in Tabbed, a Disconnect or Reconnect button in Stacked.
    @ViewBuilder
    private func connectionControl(
        isConnected: Bool,
        accessibilityName: String,
        action: @escaping () -> Void
    ) -> some View {
        switch layout {
        case .tabbed:
            Toggle(accessibilityName, isOn: Binding(get: { isConnected }, set: { _ in action() }))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        case .stacked:
            if isConnected {
                Button("Disconnect", action: action)
                    .accessibilityLabel("Disconnect \(accessibilityName)")
            } else {
                Button("Reconnect", action: action)
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Reconnect \(accessibilityName)")
            }
        }
    }
}

/// A display's name on the left and its control on the right.
private struct DisplayRow<Trailing: View>: View {
    let name: String
    var isDimmed = false
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack {
            Text(name)
                .foregroundStyle(isDimmed ? .secondary : .primary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            trailing()
        }
        .controlSize(.small)
    }
}

/// What a Stacked card's header shows on the right for Displays: the main
/// action while collapsed, the shortcut once the card is open.
struct DisplaysHeaderAccessory: View {

    let isExpanded: Bool
    @EnvironmentObject private var model: DisplaysModel

    var body: some View {
        if !isExpanded && model.canToggleAll {
            if model.released.isEmpty {
                Button(model.toggleAllShortTitle) { model.toggleAll() }
            } else {
                Button(model.toggleAllShortTitle) { model.toggleAll() }
                    .buttonStyle(.borderedProminent)
            }
        } else if let shortcut = ShortcutHints.toggleDisplays {
            Text(shortcut)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: - Layout in the environment

private struct MenuLayoutKey: EnvironmentKey {
    static let defaultValue: MenuLayout = .stacked
}

extension EnvironmentValues {
    /// The container a tool view is sitting in. Set by the shell.
    var menuLayout: MenuLayout {
        get { self[MenuLayoutKey.self] }
        set { self[MenuLayoutKey.self] = newValue }
    }
}
