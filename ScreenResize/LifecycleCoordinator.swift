import AppKit
import Combine
import ScreenResizeCore

/// Connects `AppLifecycle` to the ways a Mac app starts and stops.
///
/// Every way of quitting ends in `AppLifecycle.shutdown()`:
/// - Quit from the menu, and logout, arrive as `willTerminate`.
/// - `SIGTERM`, `SIGINT` and `SIGHUP` arrive through `SignalTrap`, which then
///   exits. `exit` skips `willTerminate`, which is why the shutdown path is
///   shared instead of living in either place.
@MainActor
final class LifecycleCoordinator {

    private let lifecycle: AppLifecycle
    private var subscriptions: Set<AnyCancellable> = []
    private var signalTrap: SignalTrap?
    private var isStarted = false

    init(lifecycle: AppLifecycle) {
        self.lifecycle = lifecycle
    }

    /// Safe to call more than once.
    func start() {
        guard !isStarted else { return }
        isStarted = true

        // Launch recovery, then the tools that are on.
        lifecycle.launch()

        NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.lifecycle.shutdown() }
            }
            .store(in: &subscriptions)

        signalTrap = SignalTrap { [lifecycle] number in
            appLog("caught signal \(number), shutting down")
            lifecycle.shutdown()
            exit(0)
        }

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.lifecycle.systemWillSleep() }
            }
            .store(in: &subscriptions)
    }
}
