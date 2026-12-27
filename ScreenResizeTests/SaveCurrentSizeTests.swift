import XCTest
import ScreenResizeCore

/// Group O — saving the target window's current size as a custom size.
@MainActor
final class SaveCurrentSizeTests: XCTestCase {

    private var windowManager: MockWindowManager!
    private var defaults: UserDefaults!
    private var model: MenuBarModel!

    override func setUp() {
        super.setUp()
        windowManager = MockWindowManager()
        windowManager.storedFrame = Fixtures.frame(100, 100, 800, 600)
        defaults = UserDefaults(suiteName: "SaveCurrentSizeTests-\(UUID().uuidString)")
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

    func testO1_savesTheCurrentWindowSize() {
        model.saveCurrentSizeAsCustom()
        XCTAssertEqual(model.customSizes.map(\.id), ["800x600"])
        XCTAssertNil(model.failureMessage)
    }

    func testO2_savingTheSameSizeTwiceIsRefusedAndSurfaced() {
        model.saveCurrentSizeAsCustom()
        model.saveCurrentSizeAsCustom()
        XCTAssertEqual(model.customSizes.count, 1)
        XCTAssertNotNil(model.failureMessage, "A duplicate must be reported, not swallowed")
    }

    func testO3_doesNothingWhenThereIsNoWindow() {
        windowManager.isTrusted = false
        model.refresh()
        model.saveCurrentSizeAsCustom()
        XCTAssertTrue(model.customSizes.isEmpty)
    }
}
