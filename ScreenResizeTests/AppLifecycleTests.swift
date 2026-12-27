import XCTest
@testable import ScreenResizeCore

/// Group A — launch recovery, the shared shutdown, and turning tools on and off.
@MainActor
final class AppLifecycleTests: XCTestCase {

    private var defaults: UserDefaults!
    private var preferences: PreferencesStore!
    private var control: MockDisplayControl!
    private var keyboard: MockKeyboard!
    private var audio: MockAudio!
    private var shell: ShellModel!
    private var displays: DisplaysModel!
    private var lights: KeyboardLightsModel!
    private var lifecycle: AppLifecycle!

    private let builtin = ConnectedDisplay(id: 1, name: "Built-in Display", isBuiltin: true, isActive: true, isMirrored: false)
    private let studio = ConnectedDisplay(id: 2, name: "Studio Display", isBuiltin: false, isActive: true, isMirrored: false)

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "AppLifecycleTests-\(UUID().uuidString)")
        preferences = PreferencesStore(defaults: defaults)
        control = MockDisplayControl([builtin, studio])
        keyboard = MockKeyboard()
        audio = MockAudio()
        makeModels()
    }

    override func tearDown() {
        lifecycle = nil; lights = nil; displays = nil; shell = nil
        audio = nil; keyboard = nil; control = nil; preferences = nil; defaults = nil
        super.tearDown()
    }

    /// Stands in for a relaunch: new models over the same preferences and hardware.
    private func makeModels() {
        shell = ShellModel(preferences: preferences)
        displays = DisplaysModel(control: control, preferences: preferences)
        lights = KeyboardLightsModel(keyboard: keyboard, audio: audio, preferences: preferences, log: { _ in })
        lifecycle = AppLifecycle(shell: shell, displays: displays, lights: lights, log: { _ in })
    }

    // MARK: - Launch

    func testA1_launchRecoversBothToolsBeforeStartingAny() {
        // The last run died with a display off and the lights on.
        lifecycle.launch()
        displays.toggleAll()
        XCTAssertFalse(displays.released.isEmpty)
        preferences.lightsEnabled = true

        makeModels()
        lifecycle.launch()

        XCTAssertTrue(displays.released.isEmpty, "the display came back")
        XCTAssertEqual(keyboard.recoverCount, 2, "keyboard recovery ran on each launch")
        XCTAssertTrue(lights.isRunning)
        lights.setEnabled(false)
    }

    func testA2_launchIsIdempotent() {
        lifecycle.launch()
        lifecycle.launch()
        XCTAssertEqual(keyboard.recoverCount, 1)
    }

    func testA3_aToolThatIsOffIsRecoveredButNotStarted() {
        preferences.lightsEnabled = true
        preferences.disabledTools = [.keyboardLights]
        makeModels()
        lifecycle.launch()

        XCTAssertEqual(keyboard.recoverCount, 1)
        XCTAssertFalse(keyboard.isOpen, "no keyboard connection")
        XCTAssertFalse(lights.isRunning)
        XCTAssertEqual(audio.startCount, 0, "no audio tap")
    }

    // MARK: - Shutdown

    func testA4_shutdownRestoresTheKeyboardAndReconnectsDisplays() {
        lifecycle.launch()
        lights.setEnabled(true)
        displays.toggleAll()
        XCTAssertFalse(displays.released.isEmpty)

        lifecycle.shutdown()

        XCTAssertEqual(keyboard.restoreAndWaitCount, 1)
        XCTAssertFalse(lights.isRunning)
        XCTAssertTrue(displays.released.isEmpty)
        XCTAssertTrue(lifecycle.hasShutDown)
    }

    func testA5_shutdownStopsMirroring() {
        lifecycle.launch()
        displays.setMirroring(true)
        XCTAssertTrue(displays.isMirroring)
        lifecycle.shutdown()
        XCTAssertFalse(displays.isMirroring)
    }

    func testA6_shutdownRunsOnceHoweverManyWaysTheAppIsToldToQuit() {
        lifecycle.launch()
        lifecycle.shutdown()   // the signal handler
        lifecycle.shutdown()   // then willTerminate
        XCTAssertEqual(keyboard.restoreAndWaitCount, 1)
    }

    // MARK: - Tools on and off

    func testA7_turningDisplaysOffReconnectsAndHidesIt() {
        lifecycle.launch()
        displays.toggleAll()
        lifecycle.setTool(.displays, enabled: false)

        XCTAssertTrue(displays.released.isEmpty)
        XCTAssertEqual(shell.tools, [.windows, .keyboardLights])
    }

    func testA8_turningKeyboardLightsOffAndOnStopsAndResumesIt() {
        lifecycle.launch()
        lights.setEnabled(true)
        XCTAssertTrue(lights.isRunning)

        lifecycle.setTool(.keyboardLights, enabled: false)
        XCTAssertFalse(lights.isRunning)
        XCTAssertFalse(keyboard.isOpen)
        XCTAssertFalse(audio.isStarted)
        XCTAssertEqual(shell.tools, [.displays, .windows])

        lifecycle.setTool(.keyboardLights, enabled: true)
        XCTAssertTrue(lights.isRunning)
        XCTAssertTrue(keyboard.isOpen)
        lights.setEnabled(false)
    }

    func testA9_theChoiceSurvivesARelaunch() {
        lifecycle.setTool(.windows, enabled: false)
        makeModels()
        XCTAssertFalse(shell.isToolEnabled(.windows))
        XCTAssertEqual(defaults.stringArray(forKey: "shell.disabledTools"), ["windows"])
    }

    func testA10_sleepIsIgnoredAfterShutdown() {
        lifecycle.launch()
        lights.setEnabled(true)
        lifecycle.systemWillSleep()
        XCTAssertEqual(keyboard.restoreAndWaitCount, 1)
        lifecycle.shutdown()
        lifecycle.systemWillSleep()
        XCTAssertEqual(keyboard.restoreAndWaitCount, 2, "only the shutdown's own restore was added")
    }

    // MARK: - Shell

    func testA11_tabbedFallsBackToTheFirstToolThatIsOn() {
        shell.select(.displays)
        lifecycle.setTool(.displays, enabled: false)
        XCTAssertEqual(shell.shownTool, .windows)
        XCTAssertEqual(shell.selectedTool, .displays, "the choice is kept for when the tool returns")

        lifecycle.setTool(.windows, enabled: false)
        lifecycle.setTool(.keyboardLights, enabled: false)
        XCTAssertNil(shell.shownTool)
        XCTAssertTrue(shell.tools.isEmpty)
    }

    func testA12_aHiddenToolIsNeverCountedAsExpanded() {
        shell.setOpensCollapsed(false)
        lifecycle.setTool(.windows, enabled: false)
        XCTAssertEqual(shell.expandedTools, [.displays, .keyboardLights])
    }

    // MARK: - Signals

    func testA13_aTrappedSignalReachesTheHandlerInsteadOfKillingTheProcess() {
        let caught = expectation(description: "signal handled")
        var number: Int32?
        let trap = SignalTrap(signals: [SIGUSR2]) { received in
            number = received
            caught.fulfill()
        }
        kill(getpid(), SIGUSR2)
        wait(for: [caught], timeout: 2)
        XCTAssertEqual(number, SIGUSR2)
        _ = trap
    }

    func testA14_theTrapCoversTheThreeSignalsKeyBeatHandled() {
        XCTAssertEqual(SignalTrap.terminationSignals, [SIGTERM, SIGINT, SIGHUP])
    }
}
