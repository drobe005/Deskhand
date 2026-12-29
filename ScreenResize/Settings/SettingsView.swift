import SwiftUI
import ScreenResizeCore

/// The Settings window: one tab for the app, one per tool, one for shortcuts.
struct SettingsView: View {

    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "slider.horizontal.3") }
            DisplaysSettingsView()
                .tabItem { Label(Tool.displays.title, systemImage: Tool.displays.symbolName) }
            WindowsSettingsView()
                .tabItem { Label(Tool.windows.title, systemImage: Tool.windows.symbolName) }
            KeyboardLightsSettingsView()
                .tabItem { Label(Tool.keyboardLights.title, systemImage: Tool.keyboardLights.symbolName) }
            ShortcutsSettingsView()
                .tabItem { Label("Shortcuts", systemImage: "command") }
        }
        .frame(width: SettingsMetrics.windowWidth)
        .onAppear { ActivationPolicyCoordinator.shared.windowDidAppear() }
        .onDisappear { ActivationPolicyCoordinator.shared.windowDidDisappear() }
    }
}

// MARK: - Shared pieces

enum SettingsMetrics {
    static let windowWidth: CGFloat = 540
    static let pagePadding: CGFloat = 20
    static let groupSpacing: CGFloat = 18
    static let cardCornerRadius: CGFloat = 8
    static let rowHorizontalPadding: CGFloat = 12
    static let rowVerticalPadding: CGFloat = 8
    static let presetListHeight: CGFloat = 264
    static let sizeFieldWidth: CGFloat = 84
}

/// The app's name as the bundle gives it, so text that names the app follows
/// the bundle and is not typed into views.
enum AppInfo {
    static var name: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "This app"
    }
}

/// One tab's content: groups stacked top to bottom.
struct SettingsPage<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.groupSpacing) {
            content()
        }
        .padding(SettingsMetrics.pagePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A titled card of rows with an optional note under it.
///
/// Deliberately not a `Form`. A `KeyboardShortcuts.Recorder` inside a `Form`
/// focuses but never records, because the form takes the keystroke first. Every
/// tab uses this so they all look alike, recorders or not.
struct SettingsGroup<Content: View>: View {
    var title: String?
    var footer: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: SettingsMetrics.cardCornerRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: SettingsMetrics.cardCornerRadius, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08))
            )
            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A row in a `SettingsGroup`: text on the left, a control on the right.
struct SettingsRow<Trailing: View>: View {
    let title: String
    var subtitle: String?
    var symbolName: String?
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            if let symbolName {
                Image(systemName: symbolName)
                    .frame(width: ShellMetrics.symbolWidth)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
        .padding(.vertical, SettingsMetrics.rowVerticalPadding)
    }
}

/// The line between two rows of a card.
struct SettingsDivider: View {
    var body: some View {
        Divider().padding(.leading, SettingsMetrics.rowHorizontalPadding)
    }
}

/// A switch with no visible label of its own; the row supplies the text.
struct SettingsSwitch: View {
    let label: String
    let isOn: Bool
    let set: (Bool) -> Void

    var body: some View {
        Toggle(label, isOn: Binding(get: { isOn }, set: set))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
    }
}

/// A short state word at the right of a row: green when all is well.
struct SettingsStatus: View {
    let text: String
    var isGood = false

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(isGood ? AnyShapeStyle(Color.green) : AnyShapeStyle(.secondary))
    }
}

extension PointSize {
    /// "1512 × 982", for showing a size to the user.
    var displayText: String {
        "\(Int(widthInPoints)) × \(Int(heightInPoints))"
    }
}

// MARK: - General

struct GeneralSettingsView: View {

    @EnvironmentObject private var model: MenuBarModel
    @EnvironmentObject private var shell: ShellModel
    @EnvironmentObject private var lifecycle: AppLifecycle

    var body: some View {
        SettingsPage {
            SettingsGroup(
                title: "Menu layout",
                footer: "Change this any time. Both layouts have the same controls."
            ) {
                HStack(spacing: 12) {
                    ForEach(MenuLayout.allCases) { layout in
                        MenuLayoutChoice(
                            layout: layout,
                            isSelected: shell.layout == layout
                        ) { shell.setLayout(layout) }
                    }
                }
                .padding(SettingsMetrics.rowHorizontalPadding)
                SettingsDivider()
                SettingsRow(
                    title: "Open with tools collapsed",
                    subtitle: "Stacked layout only. Click a tool to expand it."
                ) {
                    SettingsSwitch(label: "Open with tools collapsed", isOn: shell.opensCollapsed) {
                        shell.setOpensCollapsed($0)
                    }
                }
                .disabled(shell.layout != .stacked)
            }

            SettingsGroup(
                title: "Tools in the menu",
                footer: "Turning a tool off hides it from the menu and stops it running."
            ) {
                ForEach(Tool.allCases) { tool in
                    if tool != Tool.allCases.first { SettingsDivider() }
                    SettingsRow(title: tool.title, symbolName: tool.symbolName) {
                        SettingsSwitch(label: tool.title, isOn: shell.isToolEnabled(tool)) {
                            lifecycle.setTool(tool, enabled: $0)
                        }
                    }
                }
            }

            SettingsGroup {
                SettingsRow(title: "Launch at login") {
                    SettingsSwitch(label: "Launch at login", isOn: model.launchesAtLogin) {
                        model.setLaunchesAtLogin($0)
                    }
                    .disabled(!model.launchAtLoginAvailability.isAvailable)
                }
                if case .unavailable(let reason) = model.launchAtLoginAvailability {
                    SettingsDivider()
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
                        .padding(.vertical, SettingsMetrics.rowVerticalPadding)
                }
                if model.launchAtLoginNeedsApproval {
                    SettingsDivider()
                    VStack(alignment: .leading, spacing: 6) {
                        Label("macOS is waiting for you to allow \(AppInfo.name) in Login Items.",
                              systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Open Login Items Settings…") { model.openLoginItemsSettings() }
                    }
                    .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
                    .padding(.vertical, SettingsMetrics.rowVerticalPadding)
                }
                if let error = model.launchAtLoginError {
                    SettingsDivider()
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.horizontal, SettingsMetrics.rowHorizontalPadding)
                        .padding(.vertical, SettingsMetrics.rowVerticalPadding)
                }
            }
        }
    }
}

/// One selectable layout: a small diagram of the menu, a radio mark and a caption.
struct MenuLayoutChoice: View {

    let layout: MenuLayout
    let isSelected: Bool
    let select: () -> Void

    private enum Metrics {
        static let cornerRadius: CGFloat = 8
        static let thumbnailWidth: CGFloat = 96
        static let thumbnailHeight: CGFloat = 64
        static let blockCornerRadius: CGFloat = 3
    }

    var body: some View {
        Button(action: select) {
            VStack(spacing: 6) {
                thumbnail
                HStack(spacing: 6) {
                    Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                        .foregroundStyle(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
                    Text(layout.title)
                }
                Text(layout.caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.1)) : AnyShapeStyle(.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
                    .strokeBorder(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
                                  lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(layout.title), \(layout.caption)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// A diagram of the layout: three bars for Stacked, a tab strip over one
    /// block for Tabbed.
    private var thumbnail: some View {
        VStack(spacing: 4) {
            switch layout {
            case .stacked:
                ForEach(0..<Tool.allCases.count, id: \.self) { _ in block }
            case .tabbed:
                block.frame(height: 10)
                block
            }
        }
        .padding(6)
        .frame(width: Metrics.thumbnailWidth, height: Metrics.thumbnailHeight)
        .background(
            RoundedRectangle(cornerRadius: Metrics.cornerRadius - 2, style: .continuous)
                .fill(.quinary)
        )
        .accessibilityHidden(true)
    }

    private var block: some View {
        RoundedRectangle(cornerRadius: Metrics.blockCornerRadius, style: .continuous)
            .fill(.tertiary)
    }
}
