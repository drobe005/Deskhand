import AppKit
import Combine
import ScreenResizeCore

/// The app-side half of the Displays tool: everything that needs AppKit.
///
/// Runs launch recovery, reconnects displays when the app quits, and shows the
/// tool's alerts. The alerts can be raised by the global shortcut with no menu
/// open, so they cannot live in a view.
@MainActor
final class DisplaysCoordinator {

    private let model: DisplaysModel
    private var subscriptions: Set<AnyCancellable> = []
    private var isStarted = false

    init(model: DisplaysModel) {
        self.model = model
    }

    /// Safe to call more than once.
    func start() {
        guard !isStarted else { return }
        isStarted = true

        // If the last run ended with a display off, bring it back before
        // anything else happens.
        model.recoverAtLaunch()

        NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.model.shutdown() }
            }
            .store(in: &subscriptions)

        model.$alert
            .compactMap { $0 }
            // Off the current update, so the alert's modal loop never starts
            // from inside a view update or a hotkey callback.
            .receive(on: DispatchQueue.main)
            .sink { [weak self] alert in
                MainActor.assumeIsolated { self?.present(alert) }
            }
            .store(in: &subscriptions)
    }

    private func present(_ alert: DisplaysAlert) {
        if case .onlyActiveDisplay = alert { NSSound.beep() }

        // An LSUIElement app's windows open behind everything else unless the
        // activation policy is switched, and that must go through the
        // coordinator so it stays correct with Settings or onboarding open.
        ActivationPolicyCoordinator.shared.windowDidAppear()
        let panel = NSAlert()
        panel.messageText = alert.title
        panel.informativeText = alert.message
        panel.runModal()
        ActivationPolicyCoordinator.shared.windowDidDisappear()

        model.dismissAlert()
    }
}
