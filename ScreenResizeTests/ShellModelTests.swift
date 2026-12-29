import XCTest
import ScreenResizeCore

/// Group S — the menu container: layout, tab and card state, and persistence.
@MainActor
final class ShellModelTests: XCTestCase {

    private var defaults: UserDefaults!
    private var preferences: PreferencesStore!
    private var shell: ShellModel!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "ShellModelTests-\(UUID().uuidString)")
        preferences = PreferencesStore(defaults: defaults)
        shell = ShellModel(preferences: preferences)
    }

    override func tearDown() {
        shell = nil; preferences = nil; defaults = nil
        super.tearDown()
    }

    // MARK: - Defaults

    func testS1_defaultsAreStackedAndCollapsed() {
        XCTAssertEqual(shell.layout, .stacked)
        XCTAssertTrue(shell.opensCollapsed)
        XCTAssertEqual(shell.expandedTools, [])
    }

    func testS2_everyToolIsShownInDeclarationOrder() {
        XCTAssertEqual(shell.tools, [.displays, .windows, .keyboardLights])
    }

    func testS3_defaultTabIsTheFirstTool() {
        XCTAssertEqual(shell.selectedTool, .displays)
    }

    // MARK: - Layout

    func testS4_layoutPersistsAcrossModels() {
        shell.setLayout(.tabbed)
        XCTAssertEqual(shell.layout, .tabbed)
        XCTAssertEqual(ShellModel(preferences: preferences).layout, .tabbed)
    }

    func testS5_unreadableLayoutFallsBackToStacked() {
        defaults.set("carousel", forKey: "shell.menuLayout")
        XCTAssertEqual(ShellModel(preferences: preferences).layout, .stacked)
    }

    // MARK: - Tabs

    func testS6_selectedTabPersistsAcrossModels() {
        shell.select(.keyboardLights)
        XCTAssertEqual(shell.selectedTool, .keyboardLights)
        XCTAssertEqual(ShellModel(preferences: preferences).selectedTool, .keyboardLights)
    }

    func testS7_unreadableTabFallsBackToTheFirstTool() {
        defaults.set("printers", forKey: "shell.selectedTool")
        XCTAssertEqual(ShellModel(preferences: preferences).selectedTool, .displays)
    }

    // MARK: - Cards

    func testS8_cardsExpandAndCollapseIndependently() {
        shell.toggleExpansion(of: .windows)
        shell.toggleExpansion(of: .displays)
        XCTAssertEqual(shell.expandedTools, [.windows, .displays])

        shell.toggleExpansion(of: .windows)
        XCTAssertFalse(shell.isExpanded(.windows))
        XCTAssertTrue(shell.isExpanded(.displays))
    }

    func testS9_openingTheMenuCollapsesEveryCardByDefault() {
        shell.toggleExpansion(of: .windows)
        shell.menuDidOpen()
        XCTAssertEqual(shell.expandedTools, [])
    }

    func testS10_withCollapsedOffEveryCardStartsOpen() {
        shell.setOpensCollapsed(false)
        XCTAssertEqual(shell.expandedTools, Set(Tool.allCases))

        shell.toggleExpansion(of: .windows)
        shell.menuDidOpen()
        XCTAssertEqual(shell.expandedTools, Set(Tool.allCases))
    }

    func testS11_opensCollapsedPersistsAndSeedsANewModel() {
        shell.setOpensCollapsed(false)
        let reloaded = ShellModel(preferences: preferences)
        XCTAssertFalse(reloaded.opensCollapsed)
        XCTAssertEqual(reloaded.expandedTools, Set(Tool.allCases))
    }

    func testS12_expandedCardsAreNotPersisted() {
        shell.toggleExpansion(of: .windows)
        XCTAssertEqual(ShellModel(preferences: preferences).expandedTools, [])
    }

    // MARK: - Tool metadata

    func testS13_everyToolAndLayoutHasDisplayText() {
        for tool in Tool.allCases {
            XCTAssertFalse(tool.title.isEmpty)
            XCTAssertFalse(tool.tabTitle.isEmpty)
            XCTAssertFalse(tool.symbolName.isEmpty)
        }
        for layout in MenuLayout.allCases {
            XCTAssertFalse(layout.title.isEmpty)
            XCTAssertFalse(layout.caption.isEmpty)
        }
    }
}

/// Group T — what the Windows tool tells the container to show.
@MainActor
final class WindowsToolSummaryTests: XCTestCase {

    private var windowManager: MockWindowManager!
    private var model: MenuBarModel!

    override func setUp() {
        super.setUp()
        windowManager = MockWindowManager()
        windowManager.storedFrame = Fixtures.frame(100, 100, 800, 600)
        model = MenuBarModel(
            windowManager: windowManager,
            screens: MockScreenProvider([Fixtures.primary, Fixtures.secondary]),
            frontmostTracker: MockFrontmostTracker(),
            preferences: PreferencesStore(
                defaults: UserDefaults(suiteName: "WindowsToolSummaryTests-\(UUID().uuidString)")!)
        )
    }

    override func tearDown() {
        model = nil; windowManager = nil
        super.tearDown()
    }

    func testT1_readySummaryNamesTheAppAndItsSize() throws {
        model.refresh()
        guard case .ready(let snapshot) = model.state else {
            return XCTFail("expected a ready state, got \(model.state)")
        }
        let summary = model.toolSummary
        XCTAssertEqual(summary.headline, snapshot.applicationName)
        XCTAssertEqual(summary.status,
                       "\(snapshot.applicationName) · \(snapshot.currentSizeDescription)")
        XCTAssertEqual(summary.detail,
                       "\(snapshot.currentSizeDescription) · \(snapshot.scaleDescription)")
    }

    func testT2_missingPermissionIsStatedInTheSummary() {
        windowManager.isTrusted = false
        model.refresh()
        XCTAssertEqual(model.toolSummary.status, "Needs Accessibility access")
        XCTAssertTrue(model.toolSummary.needsAttention, "The menu draws this in orange")
    }

    func testT3_noTargetWindowSummaryCarriesTheReason() {
        windowManager.focusedWindow = nil
        model.refresh()
        guard case .noTargetWindow(let reason) = model.state else {
            return XCTFail("expected no target window, got \(model.state)")
        }
        XCTAssertEqual(model.toolSummary.status, "No window to resize")
        XCTAssertEqual(model.toolSummary.detail, reason)
        XCTAssertFalse(model.toolSummary.needsAttention)
    }
}
