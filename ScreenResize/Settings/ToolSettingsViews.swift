import SwiftUI
import ScreenResizeCore

// MARK: - Displays

/// The shortcut and what is connected. Disconnecting is done from the menu.
struct DisplaysSettingsView: View {

    @EnvironmentObject private var displays: DisplaysModel
    /// Read when the tab appears, so a change made in Shortcuts shows here.
    @State private var shortcut: String?

    var body: some View {
        SettingsPage {
            SettingsGroup {
                SettingsRow(
                    title: "Disconnect or reconnect all displays",
                    subtitle: "Works from any app. Change it in Shortcuts."
                ) {
                    Text(shortcut ?? "No shortcut")
                        .font(.callout)
                        .foregroundStyle(shortcut == nil ? .secondary : .primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(.primary.opacity(0.2))
                        )
                }
            }

            SettingsGroup(
                title: "Connected now",
                footer: "Displays always come back when you quit, log out or restart."
            ) {
                ForEach(Array(displays.displays.enumerated()), id: \.element.id) { index, display in
                    if index > 0 { SettingsDivider() }
                    SettingsRow(title: display.name, symbolName: "display") {
                        if display.isBuiltin {
                            SettingsStatus(text: "Main")
                        } else if display.isMirrored {
                            SettingsStatus(text: "Mirrored")
                        } else {
                            SettingsStatus(text: "Connected", isGood: true)
                        }
                    }
                }
                ForEach(displays.released) { display in
                    SettingsDivider()
                    SettingsRow(title: display.name, symbolName: "display") {
                        SettingsStatus(text: "Disconnected")
                    }
                }
            }
        }
        .onAppear {
            shortcut = ShortcutHints.toggleDisplays
            displays.refresh()
        }
    }
}

// MARK: - Windows

/// Favorites, which presets show in the menu, and custom sizes, together.
///
/// Starring lives here rather than in the menu: a menu row is one button, and
/// a second tap target inside it is awkward to build and hard to find.
struct WindowsSettingsView: View {

    @EnvironmentObject private var model: MenuBarModel

    @State private var widthText = ""
    @State private var heightText = ""
    @State private var errorMessage: String?

    /// Parsed only when both fields are whole numbers above zero.
    private var pendingPointSize: PointSize? {
        guard let width = Int(widthText), let height = Int(heightText),
              width > 0, height > 0
        else { return nil }
        return PointSize(widthInPoints: CGFloat(width), heightInPoints: CGFloat(height))
    }

    var body: some View {
        SettingsPage {
            SettingsGroup(
                title: "Preset sizes",
                footer: "Starred sizes stay at the top of the menu, even with the switch off. "
                    + "The list scrolls through all \(ResolutionCatalog.all.count) presets."
            ) {
                HStack {
                    Text("Favorite and size")
                    Spacer()
                    Text("Show in menu")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
                .padding(.vertical, 6)
                Divider()
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(ResolutionCatalog.all.enumerated()), id: \.element.id) { index, resolution in
                            if index > 0 { SettingsDivider() }
                            SizeRow(resolution: resolution) {
                                SettingsSwitch(
                                    label: "Show \(resolution.pointSize.displayText) in menu",
                                    isOn: model.isPresetVisible(resolution)
                                ) { _ in model.togglePresetVisibility(resolution) }
                            }
                        }
                    }
                }
                .frame(height: SettingsMetrics.presetListHeight)
            }

            SettingsGroup(
                title: "Custom sizes",
                footer: "You can also save a window's current size from the menu. "
                    + "Sizes are in points, the same on any display."
            ) {
                ForEach(model.customSizes) { size in
                    SizeRow(resolution: size.resolution) {
                        Button {
                            model.removeCustomSize(size)
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(size.pointSize.displayText)")
                    }
                    SettingsDivider()
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        TextField("Width", text: $widthText)
                            .frame(width: SettingsMetrics.sizeFieldWidth)
                        Text("×").foregroundStyle(.secondary)
                        TextField("Height", text: $heightText)
                            .frame(width: SettingsMetrics.sizeFieldWidth)
                            .onSubmit(add)
                        Button("Add", action: add)
                            .disabled(pendingPointSize == nil)
                        if let ratio = pendingPointSize.flatMap(WindowGeometry.aspectRatioDescription(of:)) {
                            Text(ratio)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
                .padding(.vertical, SettingsMetrics.rowVerticalPadding)
            }
        }
    }

    private func add() {
        guard let width = Int(widthText), let height = Int(heightText) else { return }
        do {
            try model.addCustomSize(widthInPoints: width, heightInPoints: height)
            widthText = ""
            heightText = ""
            errorMessage = nil
        } catch let error as CustomSizeError {
            errorMessage = error.description
        } catch {
            errorMessage = "\(error)"
        }
    }
}

/// A star, a size and its label, then whatever control the list needs.
private struct SizeRow<Trailing: View>: View {

    let resolution: Resolution
    @ViewBuilder let trailing: () -> Trailing
    @EnvironmentObject private var model: MenuBarModel

    var body: some View {
        let isFavorite = model.isFavorite(resolution)
        HStack(spacing: 8) {
            Button {
                model.toggleFavorite(resolution)
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .foregroundStyle(isFavorite ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary))
                    .frame(width: ShellMetrics.symbolWidth)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Favorite \(resolution.pointSize.displayText)")
            .accessibilityAddTraits(isFavorite ? [.isSelected] : [])

            Text(resolution.pointSize.displayText)
                .monospacedDigit()
            if let label = resolution.label {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
        .padding(.vertical, 6)
    }
}

// MARK: - Keyboard Lights

/// Status and behaviour. The live controls stay in the menu.
struct KeyboardLightsSettingsView: View {

    @EnvironmentObject private var lights: KeyboardLightsModel
    @EnvironmentObject private var shell: ShellModel

    var body: some View {
        SettingsPage {
            SettingsGroup {
                SettingsRow(title: "Keyboard", subtitle: keyboardDetail, symbolName: "keyboard") {
                    if lights.keyboardName != nil {
                        SettingsStatus(text: "Connected", isGood: true)
                    } else if lights.isEnabled {
                        SettingsStatus(text: "Not connected")
                    } else {
                        // The keyboard is only looked for while the show is on.
                        SettingsStatus(text: "Checked when turned on")
                    }
                }
                SettingsDivider()
                SettingsRow(
                    title: "System audio access",
                    subtitle: "Needed to hear what your Mac is playing"
                ) {
                    switch lights.audioAccess {
                    case .allowed:
                        SettingsStatus(text: "Allowed", isGood: true)
                    case .denied:
                        Button("Open Privacy Settings…") { PrivacySettings.openAudioRecording() }
                            .controlSize(.small)
                    case .unknown:
                        SettingsStatus(text: "Asked when turned on")
                    }
                }
            }

            SettingsGroup(
                footer: "Nothing is saved to the keyboard. Quitting the app brings back your normal lighting."
            ) {
                SettingsRow(
                    title: "Normal lighting when music stops",
                    subtitle: "After \(Int(KeyboardLightsModel.quietDelay)) seconds of silence"
                ) {
                    SettingsSwitch(
                        label: "Normal lighting when music stops",
                        isOn: lights.restoresWhenQuiet
                    ) { lights.setRestoresWhenQuiet($0) }
                }
                SettingsDivider()
                SettingsRow(title: "Mode") {
                    Picker("Mode", selection: Binding(get: { lights.mode }, set: { lights.setMode($0) })) {
                        ForEach(LightMode.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SettingsDivider()
                SettingsRow(title: "Visualizer colours") {
                    Picker("Visualizer colours", selection: Binding(
                        get: { lights.theme }, set: { lights.setTheme($0) }
                    )) {
                        ForEach(BarTheme.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }

    private var keyboardDetail: String {
        if !shell.isToolEnabled(.keyboardLights) {
            return "Keyboard Lights is turned off in General"
        }
        if let name = lights.keyboardName { return "\(name), connected by USB" }
        if !lights.isEnabled { return "A Keychron keyboard connected by USB" }
        return "Plug in your Keychron with the USB cable"
    }
}
