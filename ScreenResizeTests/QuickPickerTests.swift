import XCTest
import ScreenResizeCore

/// Group P — the quick picker pop-up.
@MainActor
final class QuickPickerTests: XCTestCase {

    private var windowManager: MockWindowManager!
    private var defaults: UserDefaults!
    private var model: MenuBarModel!

    override func setUp() {
        super.setUp()
        windowManager = MockWindowManager()
        windowManager.storedFrame = Fixtures.frame(100, 100, 800, 600)
        defaults = UserDefaults(suiteName: "QuickPickerTests-\(UUID().uuidString)")
        model = MenuBarModel(
            windowManager: windowManager,
            screens: MockScreenProvider([Fixtures.primary, Fixtures.secondary]),
            frontmostTracker: MockFrontmostTracker(),
            preferences: PreferencesStore(defaults: defaults),
            trustMonitor: MockTrustMonitor(),
            settingsOpener: MockSettingsOpener()
        )
        model.refresh()
    }

    override func tearDown() {
        model = nil; defaults = nil; windowManager = nil
        super.tearDown()
    }

    private func resolution(_ name: String) -> Resolution { Fixtures.catalogResolution(name) }

    func testP1_withNoFavoritesPresetsFillTheNumbersInCatalogOrder() {
        let tiles = model.quickPickTiles()
        XCTAssertEqual(tiles.count, ResolutionCatalog.all.count)
        XCTAssertEqual(tiles.first?.option.id, ResolutionCatalog.all.first?.id)
        XCTAssertEqual(tiles.first?.keyNumber, 1)
        XCTAssertFalse(tiles.contains { $0.isFavorite })
    }

    func testP2_favoritesComeFirstInStarOrderSoNumbersMatchTheirHotkeys() {
        model.toggleFavorite(resolution("1280x720"))
        model.toggleFavorite(resolution("1920x1080"))

        let tiles = model.quickPickTiles()
        XCTAssertEqual(tiles[0].option.id, "1280x720")
        XCTAssertEqual(tiles[0].keyNumber, 1)
        XCTAssertEqual(tiles[1].option.id, "1920x1080")
        XCTAssertEqual(tiles[1].keyNumber, 2)
        XCTAssertTrue(tiles[0].isFavorite && tiles[1].isFavorite)
    }

    func testP3_aFavoritedPresetAppearsOnlyOnce() {
        model.toggleFavorite(resolution("1280x720"))
        let ids = model.quickPickTiles().map(\.option.id)
        XCTAssertEqual(ids.filter { $0 == "1280x720" }.count, 1)
    }

    func testP4_onlyTheFirstNineTilesGetNumbers() {
        let tiles = model.quickPickTiles()
        XCTAssertEqual(tiles.compactMap(\.keyNumber), Array(1...QuickPicker.numberedTileCount))
        XCTAssertNil(tiles[QuickPicker.numberedTileCount].keyNumber)
    }

    func testP5_hiddenPresetsAreLeftOut() {
        model.togglePresetVisibility(resolution("1280x720"))
        XCTAssertFalse(model.quickPickTiles().map(\.option.id).contains("1280x720"))
    }

    func testP6_digitKeyFindsItsTile() {
        let tiles = model.quickPickTiles()
        XCTAssertEqual(QuickPicker.tile(forKeyNumber: 2, in: tiles)?.id, tiles[1].id)
        XCTAssertNil(QuickPicker.tile(forKeyNumber: 0, in: tiles))
    }

    func testP7_noTilesWithoutAWindow() {
        windowManager.isTrusted = false
        model.refresh()
        XCTAssertTrue(model.quickPickTiles().isEmpty)
    }

    func testP8_aCleanResizeLetsThePickerClose() {
        let fitting = model.quickPickTiles().first { !$0.option.exceedsDisplay }!
        XCTAssertTrue(model.applyFromQuickPicker(fitting.option))
    }

    func testP9_aRefusedResizeKeepsThePickerOpenWithAMessage() {
        windowManager.applyBehavior = .refuse
        let fitting = model.quickPickTiles().first { !$0.option.exceedsDisplay }!
        XCTAssertFalse(model.applyFromQuickPicker(fitting.option))
        XCTAssertNotNil(model.failureMessage)
    }

    func testP10_panelIsCentredInTheVisibleFrame() {
        let origin = QuickPicker.centeredOrigin(
            for: PointSize(widthInPoints: 400, heightInPoints: 300),
            in: Fixtures.secondary.visibleFrameInAppKitPoints
        )
        // Secondary visible frame: x -1600, y 1200, 1600 x 975.
        XCTAssertEqual(origin.xInPoints, -1000)
        XCTAssertEqual(origin.yInPoints, 1537.5)
    }
}
