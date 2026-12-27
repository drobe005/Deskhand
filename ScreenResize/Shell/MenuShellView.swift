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

    var body: some View {
        VStack(alignment: .leading, spacing: ShellMetrics.gap) {
            switch shell.layout {
            case .stacked:
                StackedMenuView()
            case .tabbed:
                TabbedMenuView()
            }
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

    var body: some View {
        let isExpanded = shell.isExpanded(tool)
        let status = tool.summary(windows: windows).status

        VStack(alignment: .leading, spacing: 0) {
            Button {
                shell.toggleExpansion(of: tool)
            } label: {
                HStack(spacing: 8) {
                    ToolHeading(symbolName: tool.symbolName, title: tool.title, subtitle: status)
                    Spacer(minLength: 8)
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(tool.title), \(status)")
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                Divider().padding(.vertical, 8)
                ToolBodyView(tool: tool)
            }
        }
        .toolCard()
    }
}

// MARK: - Tabbed

/// A segmented control and one card showing the selected tool.
private struct TabbedMenuView: View {

    @EnvironmentObject private var shell: ShellModel
    @EnvironmentObject private var windows: MenuBarModel

    var body: some View {
        let tool = shell.selectedTool
        let summary = tool.summary(windows: windows)

        VStack(spacing: ShellMetrics.gap) {
            Picker("Tool", selection: Binding(
                get: { shell.selectedTool },
                set: { shell.select($0) }
            )) {
                ForEach(shell.tools) { tool in
                    Text(tool.tabTitle).tag(tool)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 0) {
                ToolHeading(symbolName: tool.symbolName, title: summary.headline, subtitle: summary.detail)
                    .accessibilityElement(children: .combine)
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
        case .windows:
            WindowsToolView()
        case .displays, .keyboardLights:
            PlaceholderToolView(tool: tool)
        }
    }
}

private extension Tool {
    /// The text the container shows for this tool. Displays and Keyboard Lights
    /// have no model yet, so they report a fixed placeholder.
    @MainActor
    func summary(windows: MenuBarModel) -> ToolSummary {
        switch self {
        case .windows:
            return windows.toolSummary
        case .displays, .keyboardLights:
            return PlaceholderToolView.summary(for: self)
        }
    }
}

/// Icon, name and one status line. Used as a Stacked card's header and as the
/// heading of the Tabbed card.
private struct ToolHeading: View {
    let symbolName: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbolName)
                .frame(width: ShellMetrics.symbolWidth)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.body.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .truncationMode(.tail)
        }
    }
}

/// Stands in for a tool that has not been built yet.
struct PlaceholderToolView: View {

    let tool: Tool

    static func summary(for tool: Tool) -> ToolSummary {
        ToolSummary(status: "Not built yet", headline: tool.title, detail: "Not built yet")
    }

    var body: some View {
        Text("\(tool.title) will appear here.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Settings on the left, Quit on the right, each with its shortcut.
private struct MenuFooterView: View {
    var body: some View {
        HStack {
            SettingsLink {
                FooterLabel(title: "Settings…", shortcut: "⌘,")
            }
            .keyboardShortcut(",")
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
    func toolCard() -> some View {
        self
            .padding(ShellMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ShellMetrics.cardCornerRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.7))
            )
            .overlay(
                RoundedRectangle(cornerRadius: ShellMetrics.cardCornerRadius, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08))
            )
    }
}
