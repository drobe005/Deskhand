import Combine
import Foundation

/// Decides when the welcome window is on screen, and which step it shows.
///
/// The window appears in two situations:
/// - **First run.** Once, until the user finishes or closes it. Two steps:
///   the tools and their permissions, then the menu layout.
/// - **Permission reminder.** Later, if the Windows tool had Accessibility
///   access and has lost it. One step. It closes by itself when access comes
///   back, and closing it by hand stops the reminder until access is granted
///   and lost again.
///
/// Skipping Accessibility during first run is allowed and is not "losing" it,
/// so it never brings the window back.
@MainActor
public final class FirstRunModel: ObservableObject {

    public enum Step: Int, CaseIterable, Sendable {
        case tools
        case layout
    }

    /// Whether the welcome window should be on screen.
    @Published public private(set) var shouldPresent: Bool
    @Published public private(set) var step: Step = .tools
    @Published public private(set) var hasCompleted: Bool

    private let preferences: PreferencesStore
    private var isTrusted = false
    private var isWindowsEnabled = true
    private var accessibilityWasGranted: Bool

    public init(preferences: PreferencesStore = PreferencesStore()) {
        self.preferences = preferences
        self.hasCompleted = preferences.hasCompletedFirstRun
        self.accessibilityWasGranted = preferences.accessibilityWasGranted
        self.shouldPresent = !preferences.hasCompletedFirstRun
    }

    /// True when the window is back only because Accessibility access was lost.
    public var isPermissionReminder: Bool { hasCompleted }

    /// e.g. "Step 1 of 2". Nil for the one-step reminder.
    public var stepLabel: String? {
        isPermissionReminder ? nil : "Step \(step.rawValue + 1) of \(Step.allCases.count)"
    }

    /// Tell the model what it needs to know. Call at launch and whenever
    /// either value changes.
    public func update(isTrusted: Bool, isWindowsEnabled: Bool) {
        self.isTrusted = isTrusted
        self.isWindowsEnabled = isWindowsEnabled
        if isTrusted && !accessibilityWasGranted {
            accessibilityWasGranted = true
            preferences.accessibilityWasGranted = true
        }
        recompute()
    }

    public func advance() {
        guard !isPermissionReminder, step == .tools else { return }
        step = .layout
    }

    public func back() {
        guard step == .layout else { return }
        step = .tools
    }

    /// The user pressed Done or closed the window. Safe to call again.
    public func finish() {
        if !hasCompleted {
            hasCompleted = true
            preferences.hasCompletedFirstRun = true
        }
        if !isTrusted && accessibilityWasGranted {
            // Seen and dismissed: do not bring the reminder back every launch.
            accessibilityWasGranted = false
            preferences.accessibilityWasGranted = false
        }
        step = .tools
        recompute()
    }

    private func recompute() {
        let lostAccess = isWindowsEnabled && !isTrusted && accessibilityWasGranted
        let present = !hasCompleted || lostAccess
        if present != shouldPresent { shouldPresent = present }
    }
}
