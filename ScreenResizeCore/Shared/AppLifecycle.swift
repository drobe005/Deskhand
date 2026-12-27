import Combine
import Foundation

/// Starts and stops the tools, in one place.
///
/// Three things live here because they have to agree with each other:
/// launch recovery, turning a tool on or off, and the single shutdown path
/// that every way of quitting goes through.
@MainActor
public final class AppLifecycle: ObservableObject {

    private let shell: ShellModel
    private let displays: DisplaysModel
    private let lights: KeyboardLightsModel
    private let log: (String) -> Void

    public private(set) var hasLaunched = false
    public private(set) var hasShutDown = false

    public init(
        shell: ShellModel,
        displays: DisplaysModel,
        lights: KeyboardLightsModel,
        log: @escaping (String) -> Void = { appLog($0) }
    ) {
        self.shell = shell
        self.displays = displays
        self.lights = lights
        self.log = log
    }

    /// Run once, as early as the app can. Safe to call again.
    ///
    /// Recovery comes first and runs for every tool, on or off: a display the
    /// last run left disconnected comes back, and a keyboard it left on the
    /// show's lighting is put right. Only then does any tool start.
    public func launch() {
        guard !hasLaunched else { return }
        hasLaunched = true

        displays.recoverAtLaunch()
        lights.recoverAtLaunch()

        if shell.isToolEnabled(.keyboardLights) { lights.activate() }
    }

    /// Turns a tool on or off. Off means hidden from the menu and not running.
    public func setTool(_ tool: Tool, enabled: Bool) {
        guard shell.isToolEnabled(tool) != enabled else { return }
        shell.setTool(tool, enabled: enabled)
        guard hasLaunched, !hasShutDown else { return }

        switch tool {
        case .displays:
            // Nothing may stay disconnected with no control left to bring it back.
            if !enabled { displays.shutdown() }
        case .keyboardLights:
            if enabled { lights.activate() } else { lights.deactivate() }
        case .windows:
            // Nothing runs for Windows except its shortcuts, which the app
            // target switches off by watching `ShellModel.disabledTools`.
            break
        }
    }

    /// The one shutdown path. Quit, logout and a caught signal all end here.
    ///
    /// Order matters only in that both happen: KeyBeat's signal handler used to
    /// restore the keyboard and exit, which would skip the displays.
    /// Does not return until the keyboard and the displays have been told.
    public func shutdown() {
        guard !hasShutDown else { return }
        hasShutDown = true
        lights.shutdown()
        displays.shutdown()
        log("shut down: keyboard lighting restored, displays reconnected")
    }

    /// The Mac is about to sleep. The keyboard gets its normal lighting back
    /// so it is not left lit by a show nobody is watching.
    public func systemWillSleep() {
        guard !hasShutDown else { return }
        lights.systemWillSleep()
    }
}
