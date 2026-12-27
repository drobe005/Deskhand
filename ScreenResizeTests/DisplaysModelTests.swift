import XCTest
import ScreenResizeCore

/// A made-up display arrangement. Nothing here touches a real monitor.
@MainActor
final class MockDisplayControl: DisplayControlling {

    var isSoftDisconnectAvailable = true
    var online: [ConnectedDisplay]
    var onConfigurationChange: (() -> Void)?

    /// Display IDs macOS should refuse to disable.
    var refusedDisplayIDs: Set<UInt32> = []
    /// Every display the mock has seen, so a disabled one can come back.
    private var known: [UInt32: ConnectedDisplay] = [:]
    private(set) var enableCalls: [(enabled: Bool, id: UInt32)] = []
    private(set) var mirroringCalls: [Bool] = []

    init(_ displays: [ConnectedDisplay]) {
        online = displays
        for display in displays { known[display.id] = display }
    }

    func onlineDisplays() -> [ConnectedDisplay] { online }

    func setEnabled(_ enabled: Bool, displayID: UInt32) -> Bool {
        enableCalls.append((enabled, displayID))
        guard isSoftDisconnectAvailable, !refusedDisplayIDs.contains(displayID) else { return false }
        if enabled {
            guard let display = known[displayID] else { return false }
            if !online.contains(where: { $0.id == displayID }) { online.append(display) }
        } else {
            online.removeAll { $0.id == displayID }
        }
        return true
    }

    func setMirroring(_ isOn: Bool) -> Bool {
        mirroringCalls.append(isOn)
        online = online.map {
            $0.isBuiltin ? $0 : ConnectedDisplay(
                id: $0.id, name: $0.name, isBuiltin: false, isActive: !isOn, isMirrored: isOn)
        }
        return true
    }

    /// Simulates the lid closing: the built-in display stops being active.
    func closeLid() {
        online = online.map {
            $0.isBuiltin ? ConnectedDisplay(
                id: $0.id, name: $0.name, isBuiltin: true, isActive: false, isMirrored: false) : $0
        }
    }
}

/// Group D — the Displays tool, entirely against the mock.
@MainActor
final class DisplaysModelTests: XCTestCase {

    private let builtin = ConnectedDisplay(
        id: 1, name: "Built-in Display", isBuiltin: true, isActive: true, isMirrored: false)
    private let studio = ConnectedDisplay(
        id: 2, name: "Studio Display", isBuiltin: false, isActive: true, isMirrored: false)
    private let dell = ConnectedDisplay(
        id: 3, name: "Dell U2723", isBuiltin: false, isActive: true, isMirrored: false)

    private var control: MockDisplayControl!
    private var preferences: PreferencesStore!
    private var model: DisplaysModel!

    override func setUp() {
        super.setUp()
        preferences = PreferencesStore(
            defaults: UserDefaults(suiteName: "DisplaysModelTests-\(UUID().uuidString)")!)
        makeModel([builtin, studio])
    }

    override func tearDown() {
        model = nil; control = nil; preferences = nil
        super.tearDown()
    }

    private func makeModel(_ displays: [ConnectedDisplay]) {
        control = MockDisplayControl(displays)
        model = DisplaysModel(control: control, preferences: preferences)
    }

    // MARK: - Reading the arrangement

    func testD1_listsBuiltInFirstAndReportsNothingReleased() {
        makeModel([studio, builtin])
        XCTAssertEqual(model.displays.map(\.name), ["Built-in Display", "Studio Display"])
        XCTAssertEqual(model.released, [])
        XCTAssertFalse(model.isReleased)
        XCTAssertEqual(model.toolSummary.status, "2 connected")
    }

    func testD2_noExternalDisplays() {
        makeModel([builtin])
        XCTAssertFalse(model.canToggleAll)
        XCTAssertFalse(model.canMirror)
        XCTAssertEqual(model.toolSummary.status, "No external displays")
    }

    // MARK: - Disconnect and reconnect

    func testD3_toggleAllDisconnectsEveryExternalDisplay() {
        makeModel([builtin, studio, dell])
        model.toggleAll()
        XCTAssertEqual(model.displays.map(\.id), [1])
        XCTAssertEqual(model.released.map(\.name), ["Dell U2723", "Studio Display"])
        XCTAssertTrue(model.isReleased)
        XCTAssertEqual(model.toggleAllShortTitle, "Reconnect")
        XCTAssertEqual(model.toolSummary.status, "2 displays released")
    }

    func testD4_toggleAllAgainReconnectsAndForgets() {
        model.toggleAll()
        XCTAssertEqual(model.toolSummary.status, "Studio Display released")
        model.toggleAll()
        XCTAssertEqual(model.displays.map(\.id), [1, 2])
        XCTAssertEqual(model.released, [])
        XCTAssertFalse(model.isReleased)
        XCTAssertEqual(preferences.releasedDisplays, [:])
    }

    func testD5_oneDisplayAtATime() {
        makeModel([builtin, studio, dell])
        model.disconnect(displayID: 3)
        XCTAssertEqual(model.released, [ReleasedDisplay(id: 3, name: "Dell U2723")])
        XCTAssertEqual(model.displays.map(\.id), [1, 2])

        model.reconnect(displayID: 3)
        XCTAssertEqual(model.released, [])
        XCTAssertEqual(Set(model.displays.map(\.id)), [1, 2, 3])
    }

    func testD6_releasedDisplaysArePersisted() {
        model.disconnect(displayID: 2)
        XCTAssertEqual(preferences.releasedDisplays, [2: "Studio Display"])
    }

    // MARK: - Safety

    func testD7_neverDisconnectsTheLastActiveDisplay() {
        control.closeLid()
        model.refresh()
        model.disconnect(displayID: 2)
        XCTAssertEqual(model.alert, .onlyActiveDisplay(name: "Studio Display"))
        XCTAssertEqual(model.released, [])
        XCTAssertTrue(control.enableCalls.isEmpty, "the system must not even be asked")
    }

    func testD8_refusalRaisesAnAlertAndRecordsNothing() {
        control.refusedDisplayIDs = [2]
        model.disconnect(displayID: 2)
        XCTAssertEqual(model.alert, .disconnectRefused(name: "Studio Display"))
        XCTAssertEqual(model.released, [])
        XCTAssertEqual(preferences.releasedDisplays, [:])

        model.dismissAlert()
        XCTAssertNil(model.alert)
    }

    func testD9_alertTextMatchesUnplug() {
        let only = DisplaysAlert.onlyActiveDisplay(name: "Studio Display")
        XCTAssertEqual(only.title, "Can't disconnect Studio Display")
        XCTAssertEqual(only.message, "It's the only active display. Open your laptop lid first.")
        let refused = DisplaysAlert.disconnectRefused(name: "Studio Display")
        XCTAssertEqual(refused.title, "Couldn't disconnect Studio Display")
        XCTAssertEqual(refused.message,
                       "macOS refused the request. Try \"Mirror to Built-in\" instead.")
    }

    func testD10_withoutThePrivateCallOnlyMirroringIsOffered() {
        control.isSoftDisconnectAvailable = false
        XCTAssertFalse(model.isSoftDisconnectAvailable)
        XCTAssertFalse(model.canToggleAll)
        XCTAssertTrue(model.canMirror)
    }

    // MARK: - Mirroring

    func testD11_mirroringTurnsOnAndOff() {
        model.setMirroring(true)
        XCTAssertTrue(model.isMirroring)
        XCTAssertTrue(model.isReleased)
        XCTAssertEqual(model.toolSummary.status, "Mirroring to Built-in")
        XCTAssertEqual(model.displays.map(\.id), [1, 2], "a mirrored display is still listed")

        model.setMirroring(false)
        XCTAssertFalse(model.isMirroring)
        XCTAssertFalse(model.isReleased)
    }

    func testD12_disconnectAllStopsMirroringFirst() {
        model.setMirroring(true)
        model.disconnectAll()
        XCTAssertEqual(control.mirroringCalls, [true, false])
        XCTAssertEqual(model.released.map(\.id), [2])
        XCTAssertFalse(model.isMirroring)
    }

    func testD13_mirroringIsNotOfferedWhileADisplayIsReleased() {
        model.disconnect(displayID: 2)
        XCTAssertFalse(model.canMirror)
    }

    // MARK: - Lifecycle

    func testD14_launchRecoveryBringsBackADisplayLeftOffByACrash() {
        // The previous run turned display 2 off and died.
        control.online = [builtin]
        preferences.releasedDisplays = [2: "Studio Display"]
        let recovered = DisplaysModel(control: control, preferences: preferences)
        XCTAssertEqual(recovered.released.map(\.id), [2])

        recovered.recoverAtLaunch()
        XCTAssertEqual(recovered.released, [])
        XCTAssertEqual(recovered.displays.map(\.id), [1, 2])
    }

    func testD15_launchRecoveryForgetsADisplayThatWasUnplugged() {
        control.online = [builtin]
        preferences.releasedDisplays = [99: "Gone"]
        let recovered = DisplaysModel(control: control, preferences: preferences)
        recovered.recoverAtLaunch()
        XCTAssertEqual(recovered.released, [])
        XCTAssertEqual(preferences.releasedDisplays, [:])
    }

    func testD16_shutdownReconnectsAndStopsMirroring() {
        model.disconnect(displayID: 2)
        model.shutdown()
        XCTAssertEqual(model.released, [])
        XCTAssertEqual(model.displays.map(\.id), [1, 2])

        model.setMirroring(true)
        model.shutdown()
        XCTAssertFalse(model.isMirroring)
    }

    func testD17_aSystemChangeRefreshesTheModel() {
        control.online = [builtin, studio, dell]
        control.onConfigurationChange?()
        XCTAssertEqual(model.displays.map(\.id), [1, 2, 3])
    }

    // MARK: - Preferences

    func testD18_releasedDisplaysRoundTripAndIgnoreBadKeys() {
        let defaults = UserDefaults(suiteName: "DisplaysModelTests-\(UUID().uuidString)")!
        let store = PreferencesStore(defaults: defaults)
        XCTAssertEqual(store.releasedDisplays, [:])
        store.releasedDisplays = [7: "Seven"]
        XCTAssertEqual(PreferencesStore(defaults: defaults).releasedDisplays, [7: "Seven"])

        defaults.set(["not a number": "x", "8": "Eight"], forKey: "displays.released")
        XCTAssertEqual(store.releasedDisplays, [8: "Eight"])
    }
}
