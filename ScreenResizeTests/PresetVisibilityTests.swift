import XCTest
import ScreenResizeCore

/// Group M — preset visibility.
@MainActor
final class PresetVisibilityTests: XCTestCase {

    private var windowManager: MockWindowManager!
    private var defaults: UserDefaults!
    private var model: MenuBarModel!

    override func setUp() {
        super.setUp()
        windowManager = MockWindowManager()
        windowManager.storedFrame = Fixtures.frame(100, 100, 800, 600)
        defaults = UserDefaults(suiteName: "PresetVisibilityTests-\(UUID().uuidString)")
        model = makeModel()
        model.refresh()
    }

    private func makeModel() -> MenuBarModel {
        MenuBarModel(
            windowManager: windowManager,
            screens: MockScreenProvider([Fixtures.primary, Fixtures.secondary]),
            frontmostTracker: MockFrontmostTracker(),
            preferences: PreferencesStore(defaults: defaults),
            trustMonitor: MockTrustMonitor(),
            settingsOpener: MockSettingsOpener()
        )
    }

    override func tearDown() {
        model = nil; defaults = nil; windowManager = nil
        super.tearDown()
    }

    private func resolution(_ name: String) -> Resolution { Fixtures.catalogResolution(name) }

    func testM1_everyPresetIsVisibleByDefault() {
        XCTAssertTrue(model.hiddenPresetResolutionIDs.isEmpty)
        XCTAssertEqual(model.presetOptions().count, ResolutionCatalog.all.count)
    }

    func testM2_togglingHidesAndShowsAPreset() {
        let hd = resolution("1280x720")
        model.togglePresetVisibility(hd)
        XCTAssertFalse(model.isPresetVisible(hd))
        model.togglePresetVisibility(hd)
        XCTAssertTrue(model.isPresetVisible(hd))
    }

    func testM3_hiddenPresetIsOmittedFromPresetOptions() {
        model.togglePresetVisibility(resolution("1280x720"))
        XCTAssertFalse(model.presetOptions().map(\.resolution.name).contains("1280x720"))
        XCTAssertEqual(model.presetOptions().count, ResolutionCatalog.all.count - 1)
    }

    func testM4_hidingAPresetDoesNotAffectItsFavoriteEntry() {
        let hd = resolution("1280x720")
        model.toggleFavorite(hd)
        model.togglePresetVisibility(hd)

        XCTAssertFalse(model.presetOptions().map(\.resolution.name).contains("1280x720"))
        XCTAssertTrue(model.favoriteOptions().map(\.resolution.name).contains("1280x720"))
    }

    func testM5_hiddenPresetsPersistAcrossModelInstances() {
        model.togglePresetVisibility(resolution("1280x720"))
        let reloaded = makeModel()
        XCTAssertEqual(reloaded.hiddenPresetResolutionIDs, ["1280x720"])
    }

    func testM6_noPresetOptionsAreOfferedWhileUntrusted() {
        model.togglePresetVisibility(resolution("1280x720"))
        windowManager.isTrusted = false
        model.refresh()
        XCTAssertTrue(model.presetOptions().isEmpty)
    }
}
