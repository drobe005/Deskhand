import XCTest
@testable import ScreenResizeCore

/// A keyboard that records what it was told. Nothing here touches USB.
@MainActor
final class MockKeyboard: KeyboardLighting {
    var onConnectionChange: ((String?) -> Void)?
    var onBarsSupportChange: ((Bool) -> Void)?

    private(set) var theme: BarTheme?
    private(set) var isDriving = false
    private(set) var frames: [(brightness: UInt8, hue: UInt8, saturation: UInt8)] = []
    private(set) var barFrames: [(bands: [Float], peaks: [Float], brightness: UInt8)] = []
    private(set) var restoreCount = 0
    private(set) var restoreAndWaitCount = 0

    private(set) var isOpen = false
    private(set) var closeCount = 0
    private(set) var recoverCount = 0

    func open() { isOpen = true }
    func close() { isOpen = false; closeCount += 1; onConnectionChange?(nil) }
    func recover() { recoverCount += 1 }
    func setTheme(_ theme: BarTheme) { self.theme = theme }
    func setDriving(_ isDriving: Bool) { self.isDriving = isDriving }
    func show(brightness: UInt8, hue: UInt8, saturation: UInt8) {
        frames.append((brightness, hue, saturation))
    }
    func showBars(_ bands: [Float], peaks: [Float], brightness: UInt8) {
        barFrames.append((bands, peaks, brightness))
    }
    func restore() { restoreCount += 1 }
    func restoreAndWait() { restoreAndWaitCount += 1 }

    func connect(_ name: String, canShowBars: Bool) {
        onConnectionChange?(name)
        onBarsSupportChange?(canShowBars)
    }
    func disconnect() {
        onConnectionChange?(nil)
        onBarsSupportChange?(false)
    }
}

/// Music made by hand. Never asks macOS for audio permission.
@MainActor
final class MockAudio: AudioLevelSource {
    var levels = Levels()
    var sensitivity: Float = 0
    var onRestartFailed: ((Error) -> Void)?
    var startError: Error?
    private(set) var isStarted = false
    private(set) var startCount = 0

    func start() throws {
        startCount += 1
        if let startError { throw startError }
        isStarted = true
    }
    func stop() { isStarted = false }

    func play(bass: Float = 0.8, loudness: Float = 0.8) {
        levels.silent = false
        levels.bass = bass
        levels.loudness = loudness
        levels.bands = [Float](repeating: 0.5, count: Levels.bandCount)
    }
    func silence() { levels = Levels() }
}

private struct FakeAudioError: LocalizedError {
    var errorDescription: String? { "Creating audio tap failed (-1)" }
}

/// Group L — the Keyboard Lights tool, entirely against mocks.
@MainActor
final class KeyboardLightsModelTests: XCTestCase {

    private var keyboard: MockKeyboard!
    private var audio: MockAudio!
    private var defaults: UserDefaults!
    private var preferences: PreferencesStore!
    private var model: KeyboardLightsModel!
    private var logged: [String] = []
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000)

    override func setUp() {
        super.setUp()
        keyboard = MockKeyboard()
        audio = MockAudio()
        defaults = UserDefaults(suiteName: "KeyboardLightsModelTests-\(UUID().uuidString)")
        preferences = PreferencesStore(defaults: defaults)
        logged = []
        makeModel()
    }

    override func tearDown() {
        model = nil; preferences = nil; defaults = nil; audio = nil; keyboard = nil
        super.tearDown()
    }

    private func makeModel() {
        model = KeyboardLightsModel(
            keyboard: keyboard, audio: audio, preferences: preferences,
            log: { [weak self] in self?.logged.append($0) }
        )
    }

    /// Turns the tool on without its timer, so frames are driven by hand.
    private func turnOn() {
        preferences.lightsEnabled = true
        makeModel()
        keyboard.connect("Keychron K2 HE", canShowBars: true)
        model.startWithoutLoop()
    }

    // MARK: - Defaults and preferences

    func testL1_startsOffSoNoPermissionIsAskedBeforeFirstUse() {
        XCTAssertFalse(model.isEnabled)
        model.activate()
        XCTAssertFalse(model.isRunning)
        XCTAssertEqual(audio.startCount, 0)
        XCTAssertEqual(model.toolSummary.status, "Off")
    }

    func testL2_defaultsMatchKeyBeat() {
        XCTAssertEqual(model.mode, .pulse)
        XCTAssertEqual(model.theme, .classic)
        XCTAssertEqual(model.smoothness, 0.35)
        XCTAssertEqual(model.sensitivity, 0.6)
        XCTAssertEqual(model.maxBrightness, 1.0)
        XCTAssertEqual(model.idleBrightness, 0.12)
        XCTAssertTrue(model.restoresWhenQuiet)
    }

    func testL3_everySettingIsSavedUnderALightsKey() {
        model.setMode(.visualizer)
        model.setTheme(.fire)
        model.setSmoothness(0.9)
        model.setSensitivity(0.2)
        model.setMaxBrightness(0.7)
        model.setIdleBrightness(0.3)
        model.setRestoresWhenQuiet(false)
        model.setEnabled(true)

        XCTAssertEqual(defaults.string(forKey: "lights.mode"), "Visualizer")
        XCTAssertEqual(defaults.string(forKey: "lights.theme"), "Fire")
        XCTAssertEqual(defaults.double(forKey: "lights.smoothness"), 0.9)
        XCTAssertEqual(defaults.double(forKey: "lights.sensitivity"), 0.2)
        XCTAssertEqual(defaults.double(forKey: "lights.maxBrightness"), 0.7)
        XCTAssertEqual(defaults.double(forKey: "lights.idleBrightness"), 0.3)
        XCTAssertEqual(defaults.object(forKey: "lights.restoreWhenQuiet") as? Bool, false)
        XCTAssertEqual(defaults.object(forKey: "lights.enabled") as? Bool, true)

        // None of KeyBeat's bare keys are written.
        for bare in ["enabled", "mode", "sensitivity", "maxBrightness", "idleBrightness",
                     "theme", "smoothness", "restoreWhenQuiet", "debug", "debugSilent",
                     "originalLighting", "originalPerKeyPackets"] {
            XCTAssertNil(defaults.object(forKey: bare), "bare key \(bare) must not be used")
        }
    }

    func testL4_settingsSurviveANewModel() {
        model.setMode(.beatHop)
        model.setTheme(.ice)
        model.setSensitivity(0.25)
        makeModel()
        XCTAssertEqual(model.mode, .beatHop)
        XCTAssertEqual(model.theme, .ice)
        XCTAssertEqual(model.sensitivity, 0.25)
    }

    func testL5_sensitivityAndThemeReachTheHardware() {
        XCTAssertEqual(audio.sensitivity, 0.6)
        XCTAssertEqual(keyboard.theme, .classic)
        model.setSensitivity(0.9)
        model.setTheme(.neon)
        XCTAssertEqual(audio.sensitivity, 0.9)
        XCTAssertEqual(keyboard.theme, .neon)
    }

    func testL6_savedKeyboardLightingRoundTripsAndClears() {
        XCTAssertNil(preferences.savedKeyboardLighting)
        preferences.savedKeyboardLighting = [200, 5, 127, 30, 255]
        preferences.savedKeyboardPerKeyPackets = [[0xA8, 0x08, 1], [0xA8, 0x0A, 0, 9]]
        XCTAssertEqual(preferences.savedKeyboardLighting, [200, 5, 127, 30, 255])
        XCTAssertEqual(preferences.savedKeyboardPerKeyPackets ?? [], [[0xA8, 0x08, 1], [0xA8, 0x0A, 0, 9]])
        XCTAssertNotNil(defaults.object(forKey: "lights.originalLighting"))

        preferences.savedKeyboardLighting = nil
        preferences.savedKeyboardPerKeyPackets = nil
        XCTAssertNil(preferences.savedKeyboardLighting)
        XCTAssertNil(preferences.savedKeyboardPerKeyPackets)
    }

    // MARK: - On and off

    func testL7_turningOnStartsListeningAndTurningOffRestoresTheKeyboard() {
        model.activate()
        model.setEnabled(true)
        XCTAssertTrue(model.isRunning)
        XCTAssertTrue(audio.isStarted)
        XCTAssertTrue(keyboard.isDriving)

        model.setEnabled(false)
        XCTAssertFalse(model.isRunning)
        XCTAssertFalse(audio.isStarted)
        XCTAssertFalse(keyboard.isDriving)
        XCTAssertEqual(keyboard.restoreCount, 1)
    }

    func testL8_launchStartsAToolThatWasLeftOn() {
        preferences.lightsEnabled = true
        makeModel()
        XCTAssertFalse(model.isRunning, "nothing runs before activate()")
        model.activate()
        XCTAssertTrue(model.isRunning)
        model.setEnabled(false)
    }

    func testL9_shutdownWaitsForTheKeyboardToBeRestored() {
        model.activate()
        model.setEnabled(true)
        model.shutdown()
        XCTAssertFalse(model.isRunning)
        XCTAssertFalse(audio.isStarted)
        XCTAssertEqual(keyboard.restoreAndWaitCount, 1)
        XCTAssertTrue(model.isEnabled, "quitting must not turn the tool off for next time")
    }

    func testL10_audioFailureIsReportedNotSwallowed() {
        audio.startError = FakeAudioError()
        turnOn()
        XCTAssertEqual(model.audioError, "Creating audio tap failed (-1)")
        XCTAssertEqual(model.problem, .cannotHearAudio("Creating audio tap failed (-1)"))
        XCTAssertEqual(model.toolSummary.status, "Can't hear audio")
        XCTAssertTrue(model.toolSummary.needsAttention)
        XCTAssertTrue(logged.contains { $0.hasPrefix("ERROR audio capture did not start") })
    }

    func testL11_aFailedRestartAfterAnOutputChangeIsReported() {
        turnOn()
        XCTAssertNil(model.audioError)
        audio.onRestartFailed?(FakeAudioError())
        XCTAssertEqual(model.audioError, "Creating audio tap failed (-1)")
    }

    // MARK: - Keyboard status

    func testL12_keyboardNotFound() {
        preferences.lightsEnabled = true
        makeModel()
        XCTAssertEqual(model.problem, .keyboardNotFound)
        XCTAssertEqual(model.toolSummary.status, "Keyboard not found")
        XCTAssertTrue(model.toolSummary.needsAttention)

        keyboard.connect("Keychron K2 HE", canShowBars: true)
        XCTAssertNil(model.problem)
        XCTAssertEqual(model.toolSummary.headline, "Keychron K2 HE")
        XCTAssertEqual(model.toolSummary.status, "Keychron K2 HE · Pulse")

        keyboard.disconnect()
        XCTAssertEqual(model.problem, .keyboardNotFound)
    }

    func testL13_visualizerFallsBackToPulseOnAKeyboardWithoutBars() {
        turnOn()
        keyboard.connect("Keychron Q1", canShowBars: false)
        model.setMode(.visualizer)
        XCTAssertTrue(model.isVisualizerFallingBack)

        audio.play()
        model.tick(now: t0)
        XCTAssertTrue(keyboard.barFrames.isEmpty)
        XCTAssertEqual(keyboard.frames.count, 1, "it pulses instead")
    }

    // MARK: - The loop

    func testL14_nothingIsSentUntilThereIsMusic() {
        turnOn()
        audio.silence()
        model.tick(now: t0)
        XCTAssertTrue(keyboard.frames.isEmpty)
        XCTAssertTrue(model.isResting)
        XCTAssertEqual(model.toolSummary.status, "No music playing")
        XCTAssertFalse(model.toolSummary.needsAttention, "Silence is not a problem")
    }

    func testL15_musicLightsTheKeyboardWithinTheBrightnessRange() {
        turnOn()
        model.setSmoothness(0)
        model.setIdleBrightness(0.2)
        model.setMaxBrightness(0.5)
        audio.play(bass: 1, loudness: 1)
        model.tick(now: t0)

        XCTAssertFalse(model.isResting)
        let frame = try? XCTUnwrap(keyboard.frames.last)
        XCTAssertEqual(frame?.brightness, UInt8(0.5 * 255), "full energy reaches max brightness")
        XCTAssertEqual(frame?.saturation, 255)
    }

    func testL16_visualizerDrawsBarsAtMaxBrightness() {
        turnOn()
        model.setMode(.visualizer)
        model.setSmoothness(0)
        model.setMaxBrightness(0.8)
        audio.play()
        model.tick(now: t0)

        XCTAssertTrue(keyboard.frames.isEmpty)
        let bars = keyboard.barFrames.last
        XCTAssertEqual(bars?.bands, [Float](repeating: 0.5, count: Levels.bandCount))
        XCTAssertEqual(bars?.peaks, [Float](repeating: 0.5, count: Levels.bandCount))
        XCTAssertEqual(bars?.brightness, UInt8(0.8 * 255))
    }

    func testL17_afterFiveQuietSecondsTheKeyboardGetsItsLightingBack() {
        turnOn()
        audio.play()
        model.tick(now: t0)
        audio.silence()
        model.tick(now: t0.addingTimeInterval(1))
        XCTAssertFalse(model.isResting)
        XCTAssertEqual(keyboard.restoreCount, 0)

        model.tick(now: t0.addingTimeInterval(1 + KeyboardLightsModel.quietDelay + 0.1))
        XCTAssertTrue(model.isResting)
        XCTAssertEqual(keyboard.restoreCount, 1)

        // Restored once, not on every quiet frame.
        model.tick(now: t0.addingTimeInterval(20))
        XCTAssertEqual(keyboard.restoreCount, 1)

        // Music again: it takes over again.
        audio.play()
        model.tick(now: t0.addingTimeInterval(21))
        XCTAssertFalse(model.isResting)
    }

    func testL18_withRestoreWhenQuietOffItKeepsTheIdleGlow() {
        turnOn()
        model.setRestoresWhenQuiet(false)
        model.setSmoothness(0)
        audio.silence()
        model.tick(now: t0.addingTimeInterval(60))
        XCTAssertFalse(model.isResting)
        XCTAssertEqual(keyboard.restoreCount, 0)
        XCTAssertEqual(keyboard.frames.last?.brightness, UInt8(0.12 * 255))
    }

    func testL19_beatHopJumpsToANewColourOnEachBeat() {
        turnOn()
        model.setMode(.beatHop)
        audio.play()
        model.tick(now: t0)
        let before = keyboard.frames.last?.hue
        audio.levels.beatCount += 1
        model.tick(now: t0.addingTimeInterval(0.025))
        XCTAssertNotEqual(keyboard.frames.last?.hue, before)
    }

    func testL20_theMeterFollowsTheMusicAndClearsWhenOff() {
        model.activate()
        model.setEnabled(true)
        keyboard.connect("Keychron K2 HE", canShowBars: true)
        audio.play()
        model.tick(now: t0)
        model.tick(now: t0.addingTimeInterval(0.025))
        XCTAssertEqual(model.meter.bands, [Float](repeating: 0.5, count: Levels.bandCount))

        model.setEnabled(false)
        XCTAssertEqual(model.meter.bands, [Float](repeating: 0, count: Levels.bandCount))
    }

    func testL21_debugSilentPretendsNothingIsPlaying() {
        turnOn()
        defaults.set(true, forKey: "lights.debugSilent")
        audio.play()
        model.tick(now: t0)
        XCTAssertTrue(keyboard.frames.isEmpty)
        XCTAssertTrue(model.isResting)
    }

    // MARK: - Turned off in Settings

    func testL26_noKeyboardIsConnectedUntilTheToolIsActivated() {
        XCTAssertFalse(keyboard.isOpen)
        model.activate()
        XCTAssertTrue(keyboard.isOpen)
        XCTAssertTrue(model.isActive)
    }

    func testL27_deactivatingStopsEverythingAndLetsGoOfTheKeyboard() {
        model.activate()
        model.setEnabled(true)
        keyboard.connect("Keychron K2 HE", canShowBars: true)

        model.deactivate()
        XCTAssertFalse(model.isActive)
        XCTAssertFalse(model.isRunning)
        XCTAssertFalse(audio.isStarted)
        XCTAssertFalse(keyboard.isDriving)
        XCTAssertFalse(keyboard.isOpen)
        XCTAssertEqual(keyboard.closeCount, 1)
        XCTAssertNil(model.keyboardName)
        XCTAssertTrue(model.isEnabled, "the menu switch keeps its setting for when the tool comes back")

        model.activate()
        XCTAssertTrue(model.isRunning, "back on, it resumes")
        model.setEnabled(false)
    }

    func testL28_theMenuSwitchDoesNotStartAToolThatIsOffInSettings() {
        model.setEnabled(true)
        XCTAssertFalse(model.isRunning)
        XCTAssertEqual(audio.startCount, 0)
    }

    func testL29_sleepHandsTheKeyboardBackOnlyWhileRunning() {
        model.systemWillSleep()
        XCTAssertEqual(keyboard.restoreAndWaitCount, 0)
        model.activate()
        model.setEnabled(true)
        model.systemWillSleep()
        XCTAssertEqual(keyboard.restoreAndWaitCount, 1)
        model.setEnabled(false)
    }

    func testL30_audioAccessIsOnlyKnownWhileTheShowIsOn() {
        XCTAssertEqual(model.audioAccess, .unknown)
        model.activate()
        model.setEnabled(true)
        XCTAssertEqual(model.audioAccess, .allowed)
        model.setEnabled(false)
        XCTAssertEqual(model.audioAccess, .unknown)

        audio.startError = FakeAudioError()
        model.setEnabled(true)
        XCTAssertEqual(model.audioAccess, .denied)
        model.setEnabled(false)
    }

    // MARK: - Carried-over data

    func testL22_modeTextAndThemeColoursMatchKeyBeat() {
        XCTAssertEqual(LightMode.allCases.map(\.title), ["Pulse", "Spectrum", "Beat Hop", "Visualizer"])
        XCTAssertEqual(BarTheme.allCases.map(\.rawValue), ["Classic", "Rainbow", "Fire", "Ice", "Neon"])
        XCTAssertEqual(BarTheme.classic.color(row: 0, band: 0).hue, 0, "top row is red")
        XCTAssertEqual(BarTheme.classic.color(row: 5, band: 0).hue, 85, "bottom row is green")
        XCTAssertNil(BarTheme.classic.unlit)
        XCTAssertNotNil(BarTheme.neon.unlit)
        model.setMode(.visualizer)
        XCTAssertEqual(model.modeDescription, "Visualizer · Classic")
        model.setMode(.pulse)
        XCTAssertEqual(model.modeDescription, "Pulse")
    }

    func testL23_keyLayoutDescribesAllEightyFourKeys() {
        XCTAssertEqual(KeyLayout.keys.count, KeyLayout.ledCount)
        XCTAssertEqual(KeyLayout.bandCount, Levels.bandCount)
        XCTAssertTrue(KeyLayout.keys.allSatisfy {
            (0..<KeyLayout.rows).contains($0.row) && (0..<KeyLayout.bandCount).contains($0.band)
        })
        XCTAssertEqual(KeyLayout.keys[KeyLayout.spaceIndex].row, KeyLayout.rows - 1)
    }

    // MARK: - Analyzer

    func testL24_analyzerHearsSilenceAsSilence() {
        let analyzer = Analyzer()
        let quiet = [Float](repeating: 0, count: 8192)
        quiet.withUnsafeBufferPointer { analyzer.push($0, sampleRate: 48_000) }
        XCTAssertTrue(analyzer.levels.silent)
        XCTAssertEqual(analyzer.levels.bands, [Float](repeating: 0, count: Levels.bandCount))
    }

    func testL25_analyzerPutsABassToneInTheLowBands() {
        let analyzer = Analyzer()
        let tone = (0..<16_384).map { Float(sin(2 * Double.pi * 80 * Double($0) / 48_000)) * 0.5 }
        tone.withUnsafeBufferPointer { analyzer.push($0, sampleRate: 48_000) }
        let levels = analyzer.levels
        XCTAssertFalse(levels.silent)
        XCTAssertGreaterThan(levels.bass, levels.high)
        let loudest = levels.bands.firstIndex(of: levels.bands.max() ?? 0) ?? -1
        XCTAssertLessThan(loudest, 4, "80 Hz belongs at the left of the meter")

        analyzer.reset()
        XCTAssertTrue(analyzer.levels.silent)
    }
}
