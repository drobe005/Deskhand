import Foundation

/// Everything the Keyboard Lights tool asks of a keyboard.
///
/// Behind a protocol so the model is tested without a keyboard attached, and
/// so nothing in a test ever changes a real keyboard's lighting.
///
/// Every call returns at once. The real implementation does its USB work on
/// its own queue, never on the main thread.
@MainActor
public protocol KeyboardLighting: AnyObject {
    /// Called with the keyboard's name when one connects, and nil when it goes.
    var onConnectionChange: ((String?) -> Void)? { get set }

    /// Called when the keyboard becomes able, or unable, to draw spectrum bars
    /// on its keys.
    var onBarsSupportChange: ((Bool) -> Void)? { get set }

    /// Starts looking for a keyboard. Nothing is connected until this is
    /// called. Safe to call again.
    func open()

    /// Puts the keyboard back how it was, then lets go of it and stops
    /// looking. Reports the keyboard as gone.
    func close()

    /// Launch recovery. If a run that crashed left a keyboard on the show's
    /// lighting, looks for it just long enough to put it right, then lets go.
    /// Does nothing when there is nothing to put right.
    func recover()

    /// Colour scheme for the bars.
    func setTheme(_ theme: BarTheme)

    /// Tells the keyboard whether the tool is running. While it is not, a
    /// keyboard found still wearing lighting from a run that crashed is put
    /// back to normal as soon as it connects.
    func setDriving(_ isDriving: Bool)

    /// One frame of whole-keyboard lighting.
    func show(brightness: UInt8, hue: UInt8, saturation: UInt8)

    /// One frame of spectrum bars. `bands` and `peaks` are 0...1, low to high.
    /// Ignored by a keyboard that cannot draw bars.
    func showBars(_ bands: [Float], peaks: [Float], brightness: UInt8)

    /// Puts the keyboard back exactly how it was.
    func restore()

    /// Same as `restore`, but does not return until it has been sent. For
    /// quitting, when there is no later.
    func restoreAndWait()
}

/// Where the tool gets its picture of the music.
///
/// Behind a protocol for the same reason: tests feed levels in by hand and
/// never ask macOS for audio permission.
@MainActor
public protocol AudioLevelSource: AnyObject {
    /// Starts listening. The first call makes macOS ask for permission.
    func start() throws
    func stop()

    /// The most recent analysis.
    var levels: Levels { get }

    /// 0...1, higher detects more beats.
    var sensitivity: Float { get set }

    /// Called when listening could not resume after the output device changed.
    var onRestartFailed: ((Error) -> Void)? { get set }
}

/// The real source: a Core Audio process tap feeding the FFT analyzer.
///
/// Samples go from the tap's queue straight into the analyzer. Nothing audio
/// runs on the main thread.
@MainActor
public final class SystemAudioLevelSource: AudioLevelSource {

    public var onRestartFailed: ((Error) -> Void)?

    private let tap = AudioTap()
    private let analyzer = Analyzer()

    public init() {
        tap.onSamples = { [analyzer] samples, rate in
            analyzer.push(samples, sampleRate: rate)
        }
        tap.onRestartFailed = { [weak self] error in
            // AudioTap delivers this on the main queue.
            MainActor.assumeIsolated { self?.onRestartFailed?(error) }
        }
    }

    public func start() throws {
        try tap.start()
    }

    public func stop() {
        tap.stop()
        analyzer.reset()
    }

    public var levels: Levels { analyzer.levels }

    public var sensitivity: Float {
        get { analyzer.sensitivity }
        set { analyzer.sensitivity = newValue }
    }
}
