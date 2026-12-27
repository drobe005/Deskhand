import Combine
import Foundation

/// State of the menu's container: which layout, which tab, which cards are open.
///
/// Knows nothing about what any tool does. Lives in Core so it is unit tested
/// like `MenuBarModel`.
@MainActor
public final class ShellModel: ObservableObject {

    /// Stacked or Tabbed. Persisted.
    @Published public private(set) var layout: MenuLayout

    /// Stacked only: whether every card starts collapsed each time the menu
    /// opens. When false, every card starts open. Persisted.
    @Published public private(set) var opensCollapsed: Bool

    /// Tabbed only: the tool whose tab is showing. Persisted, so the menu
    /// reopens on the tab it was left on.
    @Published public private(set) var selectedTool: Tool

    /// Stacked only: the cards currently open. Not persisted; rebuilt from
    /// `opensCollapsed` each time the menu opens.
    @Published public private(set) var expandedTools: Set<Tool>

    /// Tools turned off in Settings. Persisted. Change it through
    /// `AppLifecycle.setTool`, which also stops the tool.
    @Published public private(set) var disabledTools: Set<Tool>

    /// The tools shown in the menu, in order: every tool that is on.
    public var tools: [Tool] { Tool.allCases.filter { !disabledTools.contains($0) } }

    /// Tabbed only: the tab to show. The selected tool, or the first tool that
    /// is on when the selected one has been turned off. Nil when none is on.
    public var shownTool: Tool? {
        disabledTools.contains(selectedTool) ? tools.first : selectedTool
    }

    private let preferences: PreferencesStore

    public init(preferences: PreferencesStore = PreferencesStore()) {
        self.preferences = preferences
        self.layout = preferences.menuLayout
        self.opensCollapsed = preferences.menuOpensCollapsed
        self.selectedTool = preferences.selectedTool
        let disabled = preferences.disabledTools
        self.disabledTools = disabled
        self.expandedTools = preferences.menuOpensCollapsed
            ? [] : Set(Tool.allCases).subtracting(disabled)
    }

    public func isToolEnabled(_ tool: Tool) -> Bool {
        !disabledTools.contains(tool)
    }

    /// Shows or hides a tool. Only the menu's side of turning a tool off:
    /// `AppLifecycle.setTool` calls this and also stops the tool.
    public func setTool(_ tool: Tool, enabled: Bool) {
        if enabled { disabledTools.remove(tool) } else { disabledTools.insert(tool) }
        preferences.disabledTools = disabledTools
        resetExpansion()
    }

    public func setLayout(_ layout: MenuLayout) {
        self.layout = layout
        preferences.menuLayout = layout
    }

    public func setOpensCollapsed(_ opensCollapsed: Bool) {
        self.opensCollapsed = opensCollapsed
        preferences.menuOpensCollapsed = opensCollapsed
        resetExpansion()
    }

    public func select(_ tool: Tool) {
        selectedTool = tool
        preferences.selectedTool = tool
    }

    public func isExpanded(_ tool: Tool) -> Bool {
        expandedTools.contains(tool)
    }

    /// Opens a closed card or closes an open one. Cards are independent: any
    /// number can be open at once.
    public func toggleExpansion(of tool: Tool) {
        if expandedTools.contains(tool) {
            expandedTools.remove(tool)
        } else {
            expandedTools.insert(tool)
        }
    }

    /// Call each time the menu opens. Idempotent.
    public func menuDidOpen() {
        resetExpansion()
    }

    private func resetExpansion() {
        let expected: Set<Tool> = opensCollapsed ? [] : Set(tools)
        if expandedTools != expected { expandedTools = expected }
    }
}
