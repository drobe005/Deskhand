import AppKit
import SwiftUI
import ScreenResizeCore

/// The menu: a container around the tools, plus the Settings and Quit rows.
///
/// The container is chosen by `ShellModel.layout`. Both containers show the
/// same `ToolBodyView` for a tool, so a tool's controls are written once and
/// the layout only decides what surrounds them.
struct MenuShellView: View {

    @EnvironmentObject private var shell: ShellModel
    @EnvironmentObject private var windows: MenuBarModel
    @EnvironmentObject private var displays: DisplaysModel
    @EnvironmentObject private var lights: KeyboardLightsModel

    var body: some View {
        VStack(alignment: .leading, spacing: ShellMetrics.gap) {
            Group {
                if shell.tools.isEmpty {
                    Text("Every tool is turned off. Turn one on in Settings, General.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(ShellMetrics.cardPadding)
                } else {
                    switch shell.layout {
                    case .stacked:
                        StackedMenuView()
                    case .tabbed:
                        TabbedMenuView()
                    }
                }
            }
            // Tool views read this for the few details that differ by layout.
            .environment(\.menuLayout, shell.layout)
            MenuFooterView()
        }
        .padding(ShellMetrics.panelPadding)
        .frame(width: ShellMetrics.panelWidth, alignment: .leading)
        // Recompute when the menu opens, and only then. Two independent triggers
        // because a MenuBarExtra panel's onAppear is not contractually
        // guaranteed to fire on every presentation; whichever arrives is enough,
        // and both calls are idempotent.
        .onAppear { menuDidOpen() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            menuDidOpen()
        }
    }

    private func menuDidOpen() {
        windows.refresh()
        displays.refresh()
        shell.menuDidOpen()
    }
}

/// Sizes shared by both containers. Named so no bare layout number sits in a
/// view, per CLAUDE.md.
enum ShellMetrics {
    static let panelWidth: CGFloat = 340
    static let panelPadding: CGFloat = 10
    static let gap: CGFloat = 8
    static let cardPadding: CGFloat = 10
    static let cardCornerRadius: CGFloat = 10
    static let symbolWidth: CGFloat = 20
}

// MARK: - Stacked

/// Three cards, one per tool. A card's header is always visible; clicking it
/// opens the tool's controls in place.
private struct StackedMenuView: View {

    @EnvironmentObject private var shell: ShellModel

    var body: some View {
        VStack(spacing: ShellMetrics.gap) {
            ForEach(shell.tools) { tool in
                StackedToolCard(tool: tool)
            }
        }
    }
}

private struct StackedToolCard: View {

    let tool: Tool
    @EnvironmentObject private var shell: ShellModel
    @EnvironmentObject private var windows: MenuBarModel
    @EnvironmentObject private var displays: DisplaysModel
    @EnvironmentObject private var lights: KeyboardLightsModel

    var body: some View {
        let isExpanded = shell.isExpanded(tool)
        let summary = tool.summary(windows: windows, displays: displays, lights: lights)
        let status = summary.status
        let isTinted = tool.isTinted(displays: displays)

        VStack(alignment: .leading, spacing: 0) {
            // Three siblings rather than one button around the row: the
            // accessory holds its own button, and a button inside a button
            // does not get its clicks.
            HStack(spacing: 8) {
                Button {
                    shell.toggleExpansion(of: tool)
                } label: {
                    ToolHeading(
                        symbolName: tool.symbolName(displays: displays, summary: summary),
                        title: tool.title,
                        subtitle: status,
                        isTinted: isTinted,
                        needsAttention: summary.needsAttention,
                        tintsSymbol: tool == .windows
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("\(tool.title), \(status)")
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

                ToolHeaderAccessory(tool: tool, isExpanded: isExpanded)
                    .controlSize(.small)

                Button {
                    shell.toggleExpansion(of: tool)
                } label: {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: ShellMetrics.symbolWidth, height: ShellMetrics.symbolWidth)
                        .contentShape(Rectangle())
                }
                .accessibilityHidden(true)
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider().padding(.vertical, 8)
                ToolBodyView(tool: tool)
            }
        }
        .toolCard(isTinted: isTinted)
    }
}

// MARK: - Tabbed

/// A segmented control and one card showing the selected tool.
private struct TabbedMenuView: View {

    @EnvironmentObject private var shell: ShellModel
    @EnvironmentObject private var windows: MenuBarModel
    @EnvironmentObject private var displays: DisplaysModel
    @EnvironmentObject private var lights: KeyboardLightsModel

    var body: some View {
        // The shell only shows this view while at least one tool is on.
        let tool = shell.shownTool ?? shell.selectedTool
        let summary = tool.summary(windows: windows, displays: displays, lights: lights)
        let isTinted = tool.isTinted(displays: displays)

        VStack(spacing: ShellMetrics.gap) {
            Picker("Tool", selection: Binding(
                get: { tool },
                set: { shell.select($0) }
            )) {
                ForEach(shell.tools) { tool in
                    Text(tool.tabTitle).tag(tool)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    ToolHeading(
                        symbolName: tool.symbolName(displays: displays, summary: summary),
                        title: summary.headline,
                        subtitle: summary.detail,
                        isTinted: isTinted,
                        needsAttention: summary.needsAttention,
                        tintsSymbol: tool == .windows
                    )
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    if tool == .keyboardLights { KeyboardLightsSwitch() }
                }
                Divider().padding(.vertical, 8)
                ToolBodyView(tool: tool)
            }
            .toolCard()
        }
    }
}

// MARK: - Shared pieces

/// The one place a tool is mapped to its controls. Both containers use it.
private struct ToolBodyView: View {

    let tool: Tool

    var body: some View {
        switch tool {
        case .displays:
            DisplaysToolView()
        case .windows:
            WindowsToolView()
        case .keyboardLights:
            KeyboardLightsToolView()
        }
    }
}

/// What sits at the right of a Stacked card's header, beside the chevron.
private struct ToolHeaderAccessory: View {

    let tool: Tool
    let isExpanded: Bool

    var body: some View {
        switch tool {
        case .displays:
            DisplaysHeaderAccessory(isExpanded: isExpanded)
        case .windows:
            EmptyView()
        case .keyboardLights:
            KeyboardLightsSwitch()
        }
    }
}

private extension Tool {
    /// The text the container shows for this tool.
    @MainActor
    func summary(
        windows: MenuBarModel,
        displays: DisplaysModel,
        lights: KeyboardLightsModel
    ) -> ToolSummary {
        switch self {
        case .displays:
            return displays.toolSummary
        case .windows:
            return windows.toolSummary
        case .keyboardLights:
            return lights.toolSummary
        }
    }

    /// Whether the tool's card is tinted to draw the eye. Only Displays, and
    /// only while a display is released or mirrored.
    @MainActor
    func isTinted(displays: DisplaysModel) -> Bool {
        self == .displays && displays.isReleased
    }

    /// The tool's icon, which for Displays follows the status item.
    @MainActor
    func symbolName(displays: DisplaysModel, summary: ToolSummary) -> String {
        // Windows shows a lock while it waits for Accessibility access.
        if self == .windows && summary.needsAttention { return "lock" }
        return isTinted(displays: displays) ? "gamecontroller" : symbolName
    }
}

/// Icon, name and one status line. Used as a Stacked card's header and as the
/// heading of the Tabbed card.
private struct ToolHeading: View {
    let symbolName: String
    let title: String
    let subtitle: String
    var isTinted = false
    var needsAttention = false
    /// Whether the icon turns orange with the status. Only the Windows lock.
    var tintsSymbol = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbolName)
                .foregroundStyle(
                    needsAttention && tintsSymbol ? AnyShapeStyle(Color.orange)
                        : isTinted ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary)
                )
                .frame(width: ShellMetrics.symbolWidth)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.body.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(needsAttention ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary))
            }
            .lineLimit(1)
            .truncationMode(.tail)
        }
    }
}

/// Settings on the left, Quit on the right, each with its shortcut.
private struct MenuFooterView: View {
    @Environment(\.openSettings) private var openSettings
    @State private var menuWindow: NSWindow?

    var body: some View {
        HStack {
            // A button, not a `SettingsLink`: the link opens Settings and
            // leaves the menu open behind it. A menu closes when you pick
            // something from it.
            Button {
                openSettings()
                MenuPanel.close(menuWindow)
            } label: {
                FooterLabel(title: "Settings…", shortcut: "⌘,")
            }
            .keyboardShortcut(",")
            .background(WindowReader(window: $menuWindow))
            Spacer()
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                FooterLabel(title: "Quit", shortcut: "⌘Q")
            }
            .keyboardShortcut("q")
        }
        .buttonStyle(FooterButtonStyle())
    }
}

private struct FooterLabel: View {
    let title: String
    let shortcut: String

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            Text(shortcut)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}

/// Plain text that picks up a soft background on hover, so the two footer
/// actions read as clickable without looking like push buttons.
private struct FooterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FooterButton(configuration: configuration)
    }

    private struct FooterButton: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(.primary.opacity(isHovered || configuration.isPressed ? 0.1 : 0))
                )
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }
    }
}

private extension View {
    /// The rounded panel every tool sits in, in either layout.
    func toolCard(isTinted: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: ShellMetrics.cardCornerRadius, style: .continuous)
        return self
            .padding(ShellMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(Color(nsColor: .controlBackgroundColor).opacity(0.7)))
            .background(shape.fill(Color.accentColor.opacity(isTinted ? 0.18 : 0)))
            .overlay(
                shape.strokeBorder(isTinted
                    ? AnyShapeStyle(Color.accentColor.opacity(0.5))
                    : AnyShapeStyle(.primary.opacity(0.08)))
            )
    }
}

/// Closes the menu the way the user would: with the Escape key.
///
/// `MenuBarExtra` has no call for this. Closing its window directly does shut
/// it, but the status item still believes the menu is open, so the next click
/// on the icon does nothing and it takes a second one (seen 2026-12-29).
/// Escape goes through the system's own dismissal, which keeps the two in step.
@MainActor
enum MenuPanel {
    private static let escapeKeyCode: UInt16 = 53

    static func close(_ window: NSWindow?) {
        guard let window, let escape = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            characters: "\u{1B}",
            charactersIgnoringModifiers: "\u{1B}",
            isARepeat: false,
            keyCode: escapeKeyCode
        ) else { return }
        window.sendEvent(escape)
    }
}

/// Hands a view the window it is shown in.
private struct WindowReader: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            if window !== view.window { window = view.window }
        }
    }
}
