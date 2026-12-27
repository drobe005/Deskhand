import AppKit
import Combine
import ScreenResizeCore

/// The app-side half of the Keyboard Lights tool: start it at launch, and put
/// the keyboard's lighting back when the app quits.
///
/// Quitting from the menu is covered here. Being killed by a signal is not:
/// that needs the shared shutdown path, which is build step 5. Until then a
/// killed app leaves the keyboard on the show's lighting, and the crash-safe
/// copy in preferences puts it right at the next launch.
@MainActor
final class KeyboardLightsCoordinator {

    private let model: KeyboardLightsModel
    private var subscriptions: Set<AnyCancellable> = []
    private var isStarted = false

    init(model: KeyboardLightsModel) {
        self.model = model
    }

    /// Safe to call more than once.
    func start() {
        guard !isStarted else { return }
        isStarted = true

        model.launch()

        NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.model.shutdown() }
            }
            .store(in: &subscriptions)
    }
}
