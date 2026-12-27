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

    /// The tools shown in the menu, in order. Every tool for now; turning a
    /// tool off arrives with the lifecycle step.
    public let tools: [Tool] = Tool.allCases

    private let preferences: PreferencesStore

    public init(preferences: PreferencesStore = PreferencesStore()) {
        self.preferences = preferences
        self.layout = preferences.menuLayout
        self.opensCollapsed = preferences.menuOpensCollapsed
        self.selectedTool = preferences.selectedTool
        self.expandedTools = preferences.menuOpensCollapsed ? [] : Set(Tool.allCases)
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
