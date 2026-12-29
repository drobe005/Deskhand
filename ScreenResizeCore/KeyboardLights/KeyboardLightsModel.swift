import Combine
import Foundation

/// How the keyboard reacts to music. The raw value is what KeyBeat saved, and
/// is also the name shown.
public enum LightMode: String, CaseIterable, Identifiable, Sendable {
    case pulse = "Pulse"
    case spectrum = "Spectrum"
    case beatHop = "Beat Hop"
    case visualizer = "Visualizer"

    public var id: String { rawValue }
    public var title: String { rawValue }

    public var blurb: String {
        switch self {
        case .pulse: return "Brightness breathes with the bass while the color slowly drifts."
        case .spectrum: return "Color follows the sound: bass is red, vocals are green, highs are blue."
        case .beatHop: return "Every kick drum flashes and jumps to a new color."
        case .visualizer: return "Key columns become spectrum bars, bass on the left and treble on the right."
        }
    }
}

/// The live spectrum, kept apart from `KeyboardLightsModel` because it changes
/// 20 times a second. Only the meter view watches it, so the rest of the menu
/// is not redrawn on every frame.
@MainActor
public final class SpectrumMeterModel: ObservableObject {
    @Published public fileprivate(set) var bands = [Float](repeating: 0, count: Levels.bandCount)
    /// Falling "peak cap" for each bar.
    @Published public fileprivate(set) var peaks = [Float](repeating: 0, count: Levels.bandCount)

    public init() {}
}

/// The single source of truth behind the Keyboard Lights tool. KeyBeat's
/// `Engine`, with the audio and the keyboard behind protocols.
///
/// Ties audio → analysis → keyboard together and runs the lighting loop.
@MainActor
public final class KeyboardLightsModel: ObservableObject {

    // MARK: - Settings, all persisted

    @Published public private(set) var isEnabled: Bool
    @Published public private(set) var mode: LightMode
    @Published public private(set) var theme: BarTheme
    /// 0 = snappy (brightness tracks every hit), 1 = slow, gentle breathing.
    @Published public private(set) var smoothness: Double
    @Published public private(set) var sensitivity: Double
    @Published public private(set) var maxBrightness: Double
    @Published public private(set) var idleBrightness: Double
    /// Give the keyboard its normal lighting back after a few seconds of silence.
    @Published public private(set) var restoresWhenQuiet: Bool

    // MARK: - Status

    @Published public private(set) var keyboardName: String?
    /// True while music is stopped and the keyboard has its normal lighting back.
    @Published public private(set) var isResting = false
    @Published public private(set) var audioError: String?
    /// False when this keyboard cannot draw bars. Visualizer then pulses instead.
    @Published public private(set) var keyboardCanShowBars = false

    public let meter = SpectrumMeterModel()

    /// Seconds of silence before the keyboard gets its normal lighting back.
    public static let quietDelay: TimeInterval = 5
    /// The lighting loop's rate.
    public static let framesPerSecond = 40

    private let keyboard: KeyboardLighting
    private let audio: AudioLevelSource
    private let preferences: PreferencesStore
    private let log: (String) -> Void

    private var loop: Task<Void, Never>?
    /// False while the tool is turned off in Settings: nothing listens, and
    /// no keyboard is connected.
    public private(set) var isActive = false

    // Lighting state
    private var hue: Double = 0
    private var flash: Double = 0
    private var lastBeat = 0
    private var frame = 0
    private var smoothLevel: Double = 0
    private var smoothBands = [Double](repeating: 0, count: Levels.bandCount)
    private var silentSince: Date? = .distantPast
    private var peakLevels = [Float](repeating: 0, count: Levels.bandCount)
    private var peakSetAt = [Date](repeating: .distantPast, count: Levels.bandCount)

    public init(
        keyboard: KeyboardLighting,
        audio: AudioLevelSource,
        preferences: PreferencesStore = PreferencesStore(),
        log: @escaping (String) -> Void = { appLog($0) }
    ) {
        self.keyboard = keyboard
        self.audio = audio
        self.preferences = preferences
        self.log = log

        isEnabled = preferences.lightsEnabled
        mode = preferences.lightsMode
        theme = preferences.lightsTheme
        smoothness = preferences.lightsSmoothness
        sensitivity = preferences.lightsSensitivity
        maxBrightness = preferences.lightsMaxBrightness
        idleBrightness = preferences.lightsIdleBrightness
        restoresWhenQuiet = preferences.lightsRestoresWhenQuiet

        audio.sensitivity = Float(sensitivity)
        keyboard.setTheme(theme)
        keyboard.onConnectionChange = { [weak self] name in self?.keyboardName = name }
        keyboard.onBarsSupportChange = { [weak self] canShowBars in
            self?.keyboardCanShowBars = canShowBars
        }
        audio.onRestartFailed = { [weak self] error in
            self?.audioError = error.localizedDescription
        }
    }

    // MARK: - Settings

    /// Turns the tool on or off. Turning it on for the first time makes macOS
    /// ask for permission to hear system audio.
    public func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        preferences.lightsEnabled = enabled
        guard isActive else { return }
        if enabled { start() } else { stop() }
    }

    public func toggleEnabled() {
        setEnabled(!isEnabled)
    }

    public func setMode(_ mode: LightMode) {
        self.mode = mode
        preferences.lightsMode = mode
    }

    public func setTheme(_ theme: BarTheme) {
        self.theme = theme
        preferences.lightsTheme = theme
        keyboard.setTheme(theme)
    }

    public func setSmoothness(_ value: Double) {
        smoothness = value
        preferences.lightsSmoothness = value
    }

    public func setSensitivity(_ value: Double) {
        sensitivity = value
        preferences.lightsSensitivity = value
        audio.sensitivity = Float(value)
    }

    public func setMaxBrightness(_ value: Double) {
        maxBrightness = value
        preferences.lightsMaxBrightness = value
    }

    public func setIdleBrightness(_ value: Double) {
        idleBrightness = value
        preferences.lightsIdleBrightness = value
    }

    public func setRestoresWhenQuiet(_ value: Bool) {
        restoresWhenQuiet = value
        preferences.lightsRestoresWhenQuiet = value
    }

    // MARK: - Lifecycle

    public var isRunning: Bool { loop != nil }

    /// Launch recovery: puts right a keyboard that a crashed run left on the
    /// show's lighting. Run before `activate`, whether or not the tool is on.
    public func recoverAtLaunch() {
        keyboard.recover()
    }

    /// The tool is turned on in Settings: look for a keyboard, and start the
    /// show if its switch was left on. Until this is called nothing listens,
    /// nothing is lit and no keyboard is connected.
    public func activate() {
        guard !isActive else { return }
        isActive = true
        keyboard.open()
        if isEnabled { start() }
    }

    /// The tool is turned off in Settings: stop listening, put the keyboard
    /// back and let go of it. The menu switch's own setting is kept.
    public func deactivate() {
        guard isActive else { return }
        isActive = false
        stopLoopAndAudio()
        keyboard.setDriving(false)
        keyboard.close()
        keyboardName = nil
        keyboardCanShowBars = false
        audioError = nil
    }

    /// The Mac is about to sleep. Hands the keyboard its normal lighting; the
    /// loop takes over again when there is music after waking.
    public func systemWillSleep() {
        guard isRunning else { return }
        keyboard.restoreAndWait()
        silentSince = .distantPast
    }

    /// Run when the app quits. Does not return until the keyboard has been
    /// told to go back to its normal lighting.
    public func shutdown() {
        stopLoopAndAudio()
        keyboard.setDriving(false)
        keyboard.restoreAndWait()
    }

    private func start() {
        guard loop == nil else { return }
        startWithoutLoop()
        loop = Task { [weak self] in
            let interval = Duration.seconds(1) / KeyboardLightsModel.framesPerSecond
            while !Task.isCancelled {
                self?.tick(now: Date())
                try? await Task.sleep(for: interval)
            }
        }
    }

    /// Everything `start` does except the timer, so tests can drive frames by hand.
    func startWithoutLoop() {
        keyboard.setDriving(true)
        do {
            try audio.start()
            audioError = nil
        } catch {
            audioError = error.localizedDescription
            log("ERROR audio capture did not start: \(error.localizedDescription)")
        }
        lastBeat = audio.levels.beatCount
        silentSince = .distantPast // don't touch the keyboard until there's actually music
    }

    private func stop() {
        stopLoopAndAudio()
        keyboard.setDriving(false)
        keyboard.restore()
    }

    private func stopLoopAndAudio() {
        loop?.cancel()
        loop = nil
        audio.stop()
        meter.bands = [Float](repeating: 0, count: Levels.bandCount)
        meter.peaks = meter.bands
        peakLevels = meter.bands
        if isResting { isResting = false }
    }

    // MARK: - The lighting loop

    /// One frame. Called 40 times a second while the tool is on.
    func tick(now: Date) {
        var lv = audio.levels
        if preferences.lightsDebugSilent { // testing aid: pretend nothing is playing
            let beats = lv.beatCount
            lv = Levels(); lv.beatCount = beats
        }
        frame += 1

        // Smoothness for the Visualizer: bars glide up and down instead of snapping,
        // which calms the flicker of keys switching on and off. At 0 this is the raw response.
        if mode == .visualizer {
            for i in 0..<Levels.bandCount {
                let target = Double(lv.bands[i])
                let ease = target > smoothBands[i] ? pow(0.10, smoothness) : pow(0.05, smoothness)
                smoothBands[i] += (target - smoothBands[i]) * ease
                lv.bands[i] = Float(smoothBands[i])
            }
        }

        let beat = lv.beatCount != lastBeat
        lastBeat = lv.beatCount

        // Peak caps: hold at the top for a moment, then fall.
        for i in 0..<Levels.bandCount {
            let v = lv.bands[i]
            if v >= peakLevels[i] {
                peakLevels[i] = v; peakSetAt[i] = now
            } else if now.timeIntervalSince(peakSetAt[i]) > 0.45 {
                peakLevels[i] = max(v, peakLevels[i] - 0.03)
            }
        }

        let debug = preferences.lightsDebug
        if debug, frame % 40 == 0 {
            log(String(format: "silent=%d resting=%d loud=%.2f bands=%@",
                       lv.silent ? 1 : 0, isResting ? 1 : 0, lv.loudness,
                       lv.bands.map { String(Int($0 * 6 + 0.5)) }.joined()))
        }

        // No music for a while → hand the keyboard its normal lighting back until it starts again.
        if lv.silent { if silentSince == nil { silentSince = now } } else { silentSince = nil }
        if restoresWhenQuiet, let since = silentSince,
           now.timeIntervalSince(since) > Self.quietDelay {
            if !isResting { isResting = true; keyboard.restore() }
            publishMeter(lv)
            return
        }
        if isResting { isResting = false }

        let lo = idleBrightness
        let hi = max(maxBrightness, lo)
        var level: Double
        var saturation: Double = 1

        if mode == .visualizer, keyboardCanShowBars {
            keyboard.showBars(lv.bands, peaks: peakLevels,
                              brightness: UInt8(min(max(hi * 255, 0), 255)))
            if beat { flash = 1 }
            flash *= 0.86
            publishMeter(lv)
            return
        }

        switch mode {
        case .pulse, .visualizer:
            if beat { flash = 1 }
            flash *= 0.86
            hue += 0.25 + Double(lv.high) * 0.6
            let energy = Double(lv.bass) * 0.75 + Double(lv.loudness) * 0.25
            level = max(pow(energy, 1.4), flash * 0.9)

        case .spectrum:
            if beat { flash = 1 }
            flash *= 0.8
            let b = Double(lv.bass), m = Double(lv.mid), h = Double(lv.high)
            let total = b + m + h
            if total > 0.05 {
                // Weighted color: bass→red (0), mid→green (85), high→blue (170)
                let target = (m * 85 + h * 170) / total
                hue += (target - hue) * 0.15
            }
            saturation = 0.85 + 0.15 * (1 - flash) // whiten slightly on hits
            level = max(pow(Double(lv.loudness), 1.2), flash * 0.8)

        case .beatHop:
            if beat {
                flash = 1
                hue += 256 * 0.381966 // golden-ratio hop = always a clearly different color
            }
            flash *= 0.9
            level = max(flash, Double(lv.bass) * 0.35)
        }

        hue = hue.truncatingRemainder(dividingBy: 256)
        if hue < 0 { hue += 256 }

        // Smoothness: ease toward the target instead of jumping. Rising is quicker than falling,
        // like a breath in and a slow breath out. At 0 this is the raw, snappy response.
        let target = lv.silent ? 0 : min(max(level, 0), 1)
        let ease = target > smoothLevel ? pow(0.08, smoothness) : pow(0.03, smoothness)
        smoothLevel += (target - smoothLevel) * ease
        let brightness = lo + (hi - lo) * smoothLevel
        keyboard.show(brightness: UInt8(min(max(brightness * 255, 0), 255)),
                      hue: UInt8(hue),
                      saturation: UInt8(min(max(saturation * 255, 0), 255)))

        if debug, frame % 20 == 0 {
            log(String(format: "levels bass=%.2f mid=%.2f high=%.2f loud=%.2f beats=%d silent=%d bright=%.2f",
                       lv.bass, lv.mid, lv.high, lv.loudness, lv.beatCount, lv.silent ? 1 : 0, brightness))
        }

        publishMeter(lv)
    }

    /// Update the menu's live meter at ~20 fps, which keeps SwiftUI cheap.
    private func publishMeter(_ lv: Levels) {
        guard frame % 2 == 0 else { return }
        if meter.bands != lv.bands { meter.bands = lv.bands }
        if meter.peaks != peakLevels { meter.peaks = peakLevels }
    }

    // MARK: - Container text

    /// True when Visualizer is chosen but this keyboard is pulsing instead.
    public var isVisualizerFallingBack: Bool {
        mode == .visualizer && keyboardName != nil && !keyboardCanShowBars
    }

    /// What is in the way of the tool working, if anything.
    public enum Problem: Equatable {
        case keyboardNotFound
        case cannotHearAudio(String)
    }

    public var problem: Problem? {
        guard isEnabled else { return nil }
        if keyboardName == nil { return .keyboardNotFound }
        if let audioError { return .cannotHearAudio(audioError) }
        return nil
    }

    /// What is known about permission to hear system audio. macOS offers no
    /// way to ask without starting to listen, so this is only known while the
    /// show is on.
    public enum AudioAccess: Equatable {
        case allowed
        case denied
        /// The show is off, so nothing has been tried.
        case unknown
    }

    public var audioAccess: AudioAccess {
        if audioError != nil { return .denied }
        return isRunning ? .allowed : .unknown
    }

    /// e.g. "Visualizer · Classic". Colours only apply to Visualizer.
    public var modeDescription: String {
        mode == .visualizer ? "\(mode.title) · \(theme.rawValue)" : mode.title
    }

    /// What the menu's container shows for this tool, in either layout.
    public var toolSummary: ToolSummary {
        let headline = keyboardName ?? "Keyboard not found"
        guard isEnabled else {
            return ToolSummary(status: "Off", headline: headline, detail: "Off")
        }
        switch problem {
        case .keyboardNotFound:
            return ToolSummary(status: "Keyboard not found", headline: headline,
                               detail: "Plug it in with the USB cable", needsAttention: true)
        case .cannotHearAudio:
            return ToolSummary(status: "Can't hear audio", headline: headline,
                               detail: "Can't hear audio", needsAttention: true)
        case nil:
            break
        }
        if isResting {
            return ToolSummary(status: "No music playing", headline: headline,
                               detail: "No music playing")
        }
        return ToolSummary(
            status: "\(headline) · \(mode.title)",
            headline: headline,
            detail: "Connected by USB"
        )
    }
}
