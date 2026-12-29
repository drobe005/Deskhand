import Foundation

/// The three tools the menu hosts, in the order they are shown.
public enum Tool: String, CaseIterable, Identifiable, Sendable {
    case displays
    case windows
    case keyboardLights

    public var id: String { rawValue }

    /// Full name, used on a Stacked card and in Settings.
    public var title: String {
        switch self {
        case .displays: return "Displays"
        case .windows: return "Windows"
        case .keyboardLights: return "Keyboard Lights"
        }
    }

    /// Short name for the Tabbed layout's segmented control, where three full
    /// names do not fit.
    public var tabTitle: String {
        switch self {
        case .displays: return "Displays"
        case .windows: return "Windows"
        case .keyboardLights: return "Lights"
        }
    }

    /// SF Symbol name.
    public var symbolName: String {
        switch self {
        case .displays: return "display"
        case .windows: return "macwindow"
        case .keyboardLights: return "keyboard"
        }
    }
}

/// How the menu arranges the tools. The layout only changes the container:
/// both render the same tool views.
public enum MenuLayout: String, CaseIterable, Identifiable, Sendable {
    /// Three cards in one panel, each expanding in place.
    case stacked
    /// A segmented control showing one tool at a time.
    case tabbed

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .stacked: return "Stacked"
        case .tabbed: return "Tabbed"
        }
    }

    public var caption: String {
        switch self {
        case .stacked: return "All three tools in one panel"
        case .tabbed: return "One tool at a time"
        }
    }
}

/// The text a container shows for a tool, so a tool's view never has to know
/// which layout it is sitting in.
public struct ToolSummary: Equatable, Sendable {
    /// One line under the tool's name on a Stacked card, e.g. "Figma · 1512 × 982 pt".
    public let status: String
    /// Heading of the tool's card in the Tabbed layout, e.g. "Figma".
    public let headline: String
    /// Line under `headline`, e.g. "1512 × 982 pt · 2× display".
    public let detail: String
    /// True when the tool cannot work until the user does something: grant a
    /// permission, plug the keyboard in. The menu draws the status in orange.
    public let needsAttention: Bool

    public init(status: String, headline: String, detail: String, needsAttention: Bool = false) {
        self.status = status
        self.headline = headline
        self.detail = detail
        self.needsAttention = needsAttention
    }
}
