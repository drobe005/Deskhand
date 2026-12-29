import AppKit
import SwiftUI
import ScreenResizeCore

/// The welcome window: the tools and their permissions, then the menu layout.
///
/// `FirstRunModel` decides when it is shown and which step. When it comes back
/// later because Accessibility access was lost, only the first step is shown.
struct OnboardingView: View {

    @EnvironmentObject private var firstRun: FirstRunModel
    @Environment(\.dismissWindow) private var dismissWindow

    private enum Metrics {
        static let windowWidth: CGFloat = 500
        static let padding: CGFloat = 28
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch firstRun.step {
            case .tools:
                ToolsStep()
            case .layout:
                LayoutStep()
            }

            HStack(spacing: 8) {
                if let label = firstRun.stepLabel {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if firstRun.step == .layout {
                    Button("Back") { firstRun.back() }
                }
                if firstRun.step == .tools && !firstRun.isPermissionReminder {
                    Button("Continue") { firstRun.advance() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Done") {
                        firstRun.finish()
                        dismissWindow(id: onboardingWindowID)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(Metrics.padding)
        .frame(width: Metrics.windowWidth, alignment: .leading)
        // Counted rather than set directly, so closing this window does not
        // bury a Settings window that is still open.
        .onAppear { ActivationPolicyCoordinator.shared.windowDidAppear() }
        .onDisappear {
            ActivationPolicyCoordinator.shared.windowDidDisappear()
            // Closing the window with its red button counts as done.
            firstRun.finish()
        }
    }
}

// MARK: - Step 1

private struct ToolsStep: View {

    @EnvironmentObject private var firstRun: FirstRunModel
    @EnvironmentObject private var windows: MenuBarModel
    @EnvironmentObject private var shell: ShellModel
    @EnvironmentObject private var displays: DisplaysModel
    @EnvironmentObject private var lights: KeyboardLightsModel

    /// macOS shows its Accessibility prompt at most once per app. After the
    /// first click the only route left is System Settings, so the button
    /// changes to that.
    @State private var hasAskedForAccessibility = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(firstRun.isPermissionReminder
                 ? "Windows needs Accessibility access again"
                 : "Three tools, one menu bar icon")
                .font(.title2.weight(.bold))
            Text(firstRun.isPermissionReminder
                 ? "macOS has withdrawn the access that lets \(AppInfo.name) resize windows. "
                    + "Allow it again, or close this window to carry on without the Windows tool."
                 : "Each tool asks for its permission only when you turn it on. "
                    + "You can skip any of them and come back later.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        SettingsGroup {
            SettingsRow(
                title: Tool.displays.title,
                subtitle: "Disconnect an external monitor without unplugging it.",
                symbolName: Tool.displays.symbolName
            ) { displaysStatus }
            SettingsDivider()
            SettingsRow(
                title: Tool.windows.title,
                subtitle: "Resize any window to an exact size.",
                symbolName: Tool.windows.symbolName
            ) { windowsStatus }
            SettingsDivider()
            SettingsRow(
                title: Tool.keyboardLights.title,
                subtitle: "Make a Keychron keyboard react to your music.",
                symbolName: Tool.keyboardLights.symbolName
            ) { lightsStatus }
        }

        // While the grant is pending, ask once a second. Found on the first
        // real run: the row stayed on its button after access was allowed in
        // System Settings, until something happened to activate the app.
        Color.clear
            .frame(height: 0)
            .task(id: windows.isTrusted) {
                while !windows.isTrusted && !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    windows.recheckTrust()
                }
            }

        if hasAskedForAccessibility && !windows.isTrusted && shell.isToolEnabled(.windows) {
            // Newer macOS lists nothing until the app is added by hand: it sits
            // under the list's + button as "Recently Requested". Older versions
            // show a switch. The note has to cover both.
            Text("In System Settings, turn on \(AppInfo.name) in the list. If it is not "
                 + "listed, click + under the list and choose \(AppInfo.name). It only reads "
                 + "and sets a window's position and size, and sends nothing anywhere.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var displaysStatus: some View {
        if !shell.isToolEnabled(.displays) {
            SettingsStatus(text: "Turned off")
        } else if displays.isSoftDisconnectAvailable {
            SettingsStatus(text: "Ready", isGood: true)
        } else {
            SettingsStatus(text: "Mirroring only")
        }
    }

    @ViewBuilder
    private var windowsStatus: some View {
        if !shell.isToolEnabled(.windows) {
            SettingsStatus(text: "Turned off")
        } else if windows.isTrusted {
            SettingsStatus(text: "Allowed", isGood: true)
        } else if hasAskedForAccessibility {
            Button("Open System Settings…") { windows.openAccessibilitySettings() }
                .buttonStyle(.borderedProminent)
        } else {
            Button("Allow Accessibility…") {
                windows.requestPermission()
                hasAskedForAccessibility = true
            }
            .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    private var lightsStatus: some View {
        if !shell.isToolEnabled(.keyboardLights) {
            SettingsStatus(text: "Turned off")
        } else if !lights.isEnabled {
            Button("Turn On") { lights.setEnabled(true) }
        } else if case .denied = lights.audioAccess {
            Button("Open Privacy Settings…") { PrivacySettings.openAudioRecording() }
        } else {
            SettingsStatus(text: "On", isGood: true)
        }
    }
}

// MARK: - Step 2

private struct LayoutStep: View {

    @EnvironmentObject private var shell: ShellModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Pick your menu layout")
                .font(.title2.weight(.bold))
            Text("Both have the same controls. Change it any time in Settings.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        SettingsGroup {
            HStack(spacing: 12) {
                ForEach(MenuLayout.allCases) { layout in
                    MenuLayoutChoice(
                        layout: layout,
                        isSelected: shell.layout == layout
                    ) { shell.setLayout(layout) }
                }
            }
            .padding(SettingsMetrics.rowHorizontalPadding)
        }
    }
}
