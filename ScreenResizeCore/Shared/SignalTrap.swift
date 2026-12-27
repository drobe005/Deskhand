import Foundation

/// Catches termination signals so the app can clean up before it exits.
///
/// `kill`, a logout that loses patience, or Ctrl-C in a terminal would
/// otherwise end the process without `applicationWillTerminate`.
/// `SIGKILL` (Force Quit) cannot be caught by anything; launch recovery
/// covers that.
///
/// The handler runs on the main queue, as an ordinary block and not inside a
/// signal handler, so it may do anything.
public final class SignalTrap {

    public static let terminationSignals: [Int32] = [SIGTERM, SIGINT, SIGHUP]

    private let signals: [Int32]
    private var sources: [DispatchSourceSignal] = []

    public init(
        signals: [Int32] = SignalTrap.terminationSignals,
        handler: @escaping @MainActor (Int32) -> Void
    ) {
        self.signals = signals
        for number in signals {
            // The default action would kill the process before the source fires.
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated { handler(number) }
            }
            source.resume()
            sources.append(source)
        }
    }

    deinit {
        sources.forEach { $0.cancel() }
        signals.forEach { signal($0, SIG_DFL) }
    }
}
