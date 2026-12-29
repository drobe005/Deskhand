import AppKit
import SwiftUI
import ScreenResizeCore

/// Identifier for the onboarding window scene.
let onboardingWindowID = "onboarding"

/// ScreenResize lives in the menu bar. `LSUIElement` is true, so there is no Dock
/// icon and no main window in normal use.
///
/// The onboarding window is the one exception, and it exists because a first-time
/// user has no way to know the app needs Accessibility permission — or even that
/// the app launched at all. It is shown only while untrusted.
@main
struct ScreenResizeApp: App {

    @State private var hotkeys: HotkeyBinder?
    @State private var displaysCoordinator: DisplaysCoordinator?
    @State private var lifecycleCoordinator: LifecycleCoordinator?

    @StateObject private var model: MenuBarModel

    /// The menu's container: layout, selected tab, open cards, which tools are on.
    @StateObject private var shell: ShellModel

    @StateObject private var displays: DisplaysModel

    @StateObject private var lights: KeyboardLightsModel

    /// Launch recovery, turning tools on and off, and the shared shutdown.
    @StateObject private var lifecycle: AppLifecycle

    init() {
        // Built here, not in the property declarations, because the lifecycle
        // needs the other three. Nothing in these initializers starts a tool.
        let shell = ShellModel()
        let displays = DisplaysModel(control: SystemDisplayControl())
        let lights = KeyboardLightsModel(
            keyboard: KeychronKeyboard(),
            audio: SystemAudioLevelSource()
        )
        _model = StateObject(wrappedValue: MenuBarModel(
            windowManager: AXWindowManager(),
            screens: NSScreenProvider(),
            frontmostTracker: WorkspaceFrontmostTracker()
        ))
        _shell = StateObject(wrappedValue: shell)
        _displays = StateObject(wrappedValue: displays)
        _lights = StateObject(wrappedValue: lights)
        _lifecycle = StateObject(wrappedValue: AppLifecycle(
            shell: shell, displays: displays, lights: lights
        ))
    }

    var body: some Scene {
        MenuBarExtra {
            MenuShellView()
                .environmentObject(model)
                .environmentObject(shell)
                .environmentObject(displays)
                .environmentObject(lights)
        } label: {
            // The label renders as soon as the status item exists, i.e. at
            // launch. MenuShellView does not exist until the menu is first
            // opened, so this is the only place that can present onboarding on
            // first run.
            MenuBarLabel()
                .environmentObject(model)
                .environmentObject(shell)
                .environmentObject(displays)
                .onAppear {
                    // Launch recovery runs before any shortcut can fire.
                    if lifecycleCoordinator == nil {
                        let coordinator = LifecycleCoordinator(lifecycle: lifecycle)
                        coordinator.start()
                        lifecycleCoordinator = coordinator
                    }
                    if displaysCoordinator == nil {
                        let coordinator = DisplaysCoordinator(model: displays)
                        coordinator.start()
                        displaysCoordinator = coordinator
                    }
                    // The status item exists at launch, so this is the earliest
                    // reliable point to register global shortcuts.
                    if hotkeys == nil {
                        let binder = HotkeyBinder(
                            model: model,
                            quickPicker: QuickPickerController(model: model),
                            displays: displays,
                            lights: lights
                        )
                        binder.bind()
                        binder.follow(shell)
                        hotkeys = binder
                    }
                }
        }
        .menuBarExtraStyle(.window)

        Window("Welcome to ScreenResize", id: onboardingWindowID) {
            OnboardingView()
                .environmentObject(model)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        Settings {
            SettingsView()
                .environmentObject(model)
                .environmentObject(shell)
                .environmentObject(displays)
                .environmentObject(lights)
                .environmentObject(lifecycle)
        }
    }
}

/// The menu bar icon, which doubles as the onboarding presenter.
private struct MenuBarLabel: View {

    @EnvironmentObject private var model: MenuBarModel
    @EnvironmentObject private var displays: DisplaysModel
    @EnvironmentObject private var shell: ShellModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    /// Accessibility access is only asked for while the Windows tool, the
    /// one tool that needs it, is on.
    private func updateOnboarding() {
        if !model.isTrusted && shell.isToolEnabled(.windows) {
            openWindow(id: onboardingWindowID)
        } else {
            dismissWindow(id: onboardingWindowID)
        }
    }

    var body: some View {
        // A controller while a display is released or mirrored, so it is
        // obvious at a glance that a monitor is off.
        Image(systemName: displays.isReleased ? "gamecontroller" : "slider.horizontal.3")
            .help(displays.isReleased ? "External display released" : "ScreenResize")
            .onAppear { updateOnboarding() }
            // Granting permission dismisses onboarding on the spot; losing it
            // brings onboarding back. Neither needs a relaunch.
            .onChange(of: model.isTrusted) { _, _ in updateOnboarding() }
            .onChange(of: shell.disabledTools) { _, _ in updateOnboarding() }
    }
}
