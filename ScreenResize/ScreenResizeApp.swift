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

    @StateObject private var model = MenuBarModel(
        windowManager: AXWindowManager(),
        screens: NSScreenProvider(),
        frontmostTracker: WorkspaceFrontmostTracker()
    )

    /// The menu's container: layout, selected tab, open cards.
    @StateObject private var shell = ShellModel()

    @StateObject private var displays = DisplaysModel(control: SystemDisplayControl())

    @State private var displaysCoordinator: DisplaysCoordinator?

    @StateObject private var lights = KeyboardLightsModel(
        keyboard: KeychronKeyboard(),
        audio: SystemAudioLevelSource()
    )

    @State private var lightsCoordinator: KeyboardLightsCoordinator?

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
                .environmentObject(displays)
                .onAppear {
                    // Launch recovery runs before any shortcut can fire.
                    if displaysCoordinator == nil {
                        let coordinator = DisplaysCoordinator(model: displays)
                        coordinator.start()
                        displaysCoordinator = coordinator
                    }
                    if lightsCoordinator == nil {
                        let coordinator = KeyboardLightsCoordinator(model: lights)
                        coordinator.start()
                        lightsCoordinator = coordinator
                    }
                    // The status item exists at launch, so this is the earliest
                    // reliable point to register global shortcuts.
                    if hotkeys == nil {
                        let binder = HotkeyBinder(
                            model: model,
                            quickPicker: QuickPickerController(model: model),
                            displays: displays
                        )
                        binder.bind()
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
        }
    }
}

/// The menu bar icon, which doubles as the onboarding presenter.
private struct MenuBarLabel: View {

    @EnvironmentObject private var model: MenuBarModel
    @EnvironmentObject private var displays: DisplaysModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        // A controller while a display is released or mirrored, so it is
        // obvious at a glance that a monitor is off.
        Image(systemName: displays.isReleased ? "gamecontroller" : "slider.horizontal.3")
            .help(displays.isReleased ? "External display released" : "ScreenResize")
            .onAppear {
                if !model.isTrusted { openWindow(id: onboardingWindowID) }
            }
            .onChange(of: model.isTrusted) { _, isTrusted in
                // Granting permission dismisses onboarding on the spot; losing it
                // brings onboarding back. Neither needs a relaunch.
                if isTrusted {
                    dismissWindow(id: onboardingWindowID)
                } else {
                    openWindow(id: onboardingWindowID)
                }
            }
    }
}
