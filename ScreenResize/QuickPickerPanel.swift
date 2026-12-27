import AppKit
import SwiftUI
import ScreenResizeCore

/// A borderless panel that can take keyboard focus without activating the app.
///
/// Non-activating is the whole point: the app whose window is being resized
/// stays frontmost, so the target never changes underneath the picker. It also
/// means the activation policy is never touched, so this window does not go
/// through `ActivationPolicyCoordinator`.
private final class QuickPickerWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Owns the quick picker panel and its show/hide lifecycle.
@MainActor
final class QuickPickerController: NSObject, NSWindowDelegate {

    private let model: MenuBarModel
    private var panel: NSPanel?

    init(model: MenuBarModel) {
        self.model = model
    }

    func toggle() {
        if panel?.isVisible == true { close() } else { show() }
    }

    func show() {
        // Opened by a global shortcut with no menu open, so nothing has yet
        // established which window or display is being targeted.
        model.refresh()

        let panel = self.panel ?? makePanel()
        self.panel = panel

        let host = NSHostingController(
            rootView: QuickPickerView(close: { [weak self] in self?.close() })
                .environmentObject(model)
        )
        host.sizingOptions = .preferredContentSize
        panel.contentViewController = host
        panel.setContentSize(host.view.fittingSize)
        position(panel)
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel?.orderOut(nil)
        panel?.contentViewController = nil
    }

    /// Clicking anywhere else dismisses it, like Spotlight.
    func windowDidResignKey(_ notification: Notification) {
        close()
    }

    private func makePanel() -> NSPanel {
        let panel = QuickPickerWindow(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        return panel
    }

    /// Centred on the display holding the target window, falling back to the
    /// screen with the pointer when there is no window to target.
    private func position(_ panel: NSPanel) {
        let visibleFrame = model.targetDisplay?.visibleFrameInAppKitPoints
            ?? NSScreen.main.map { screen in
                AppKitPointRect(
                    origin: AppKitPointOrigin(xInPoints: screen.visibleFrame.minX,
                                              yInPoints: screen.visibleFrame.minY),
                    size: PointSize(widthInPoints: screen.visibleFrame.width,
                                    heightInPoints: screen.visibleFrame.height)
                )
            }
        guard let visibleFrame else { return }

        let size = PointSize(widthInPoints: panel.frame.width, heightInPoints: panel.frame.height)
        let origin = QuickPicker.centeredOrigin(for: size, in: visibleFrame)
        panel.setFrameOrigin(NSPoint(x: origin.xInPoints, y: origin.yInPoints))
    }
}
