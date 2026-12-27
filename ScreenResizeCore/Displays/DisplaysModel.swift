import Combine
import Foundation

/// Something the Displays tool has to tell the user outside the menu.
public enum DisplaysAlert: Equatable, Sendable {
    /// Refused on purpose: turning this display off would leave no screen on.
    case onlyActiveDisplay(name: String)
    /// macOS did not accept the disconnect request.
    case disconnectRefused(name: String)

    public var title: String {
        switch self {
        case .onlyActiveDisplay(let name): return "Can't disconnect \(name)"
        case .disconnectRefused(let name): return "Couldn't disconnect \(name)"
        }
    }

    public var message: String {
        switch self {
        case .onlyActiveDisplay:
            return "It's the only active display. Open your laptop lid first."
        case .disconnectRefused:
            return "macOS refused the request. Try \"Mirror to Built-in\" instead."
        }
    }
}

/// The single source of truth behind the Displays tool.
///
/// Carries Unplug's behaviour over unchanged: soft-disconnect external
/// displays, never the last active one, with mirroring as the fallback.
@MainActor
public final class DisplaysModel: ObservableObject {

    /// Online displays that are showing a picture or mirroring one, built-in first.
    @Published public private(set) var displays: [ConnectedDisplay] = []

    /// Displays this app turned off, by name.
    @Published public private(set) var released: [ReleasedDisplay] = []

    /// Whether any external display is mirroring the built-in one.
    @Published public private(set) var isMirroring = false

    /// Set when the user must be told something. The app target shows it and
    /// then calls `dismissAlert()`.
    @Published public private(set) var alert: DisplaysAlert?

    private let control: DisplayControlling
    private let preferences: PreferencesStore

    public init(control: DisplayControlling, preferences: PreferencesStore = PreferencesStore()) {
        self.control = control
        self.preferences = preferences
        control.onConfigurationChange = { [weak self] in self?.refresh() }
        refresh()
    }

    // MARK: - State

    public var isSoftDisconnectAvailable: Bool { control.isSoftDisconnectAvailable }

    /// External displays that can be acted on right now.
    public var externalDisplays: [ConnectedDisplay] { displays.filter { !$0.isBuiltin } }

    /// True while a display is released or mirrored. Drives the status icon.
    public var isReleased: Bool { !released.isEmpty || isMirroring }

    /// Whether the main Disconnect or Reconnect action can do anything.
    public var canToggleAll: Bool {
        isSoftDisconnectAvailable && (!released.isEmpty || !externalDisplays.isEmpty)
    }

    /// "Reconnect External Displays" while anything is released, otherwise
    /// "Disconnect External Displays".
    public var toggleAllTitle: String {
        released.isEmpty ? "Disconnect External Displays" : "Reconnect External Displays"
    }

    /// Short form of `toggleAllTitle`, for a card header.
    public var toggleAllShortTitle: String {
        released.isEmpty ? "Disconnect" : "Reconnect"
    }

    /// Mirroring needs a built-in display to mirror to, an external one to
    /// mirror, and nothing released.
    public var canMirror: Bool {
        displays.contains(where: \.isBuiltin) && !externalDisplays.isEmpty && released.isEmpty
    }

    /// Re-reads the display arrangement from the system.
    public func refresh() {
        let online = control.onlineDisplays()
        let shown = online
            .filter { $0.isActive || $0.isMirrored }
            .sorted { $0.isBuiltin && !$1.isBuiltin }
        let mirroring = online.contains { !$0.isBuiltin && $0.isMirrored }
        let stored = preferences.releasedDisplays
            .map { ReleasedDisplay(id: $0.key, name: $0.value) }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }

        if displays != shown { displays = shown }
        if isMirroring != mirroring { isMirroring = mirroring }
        if released != stored { released = stored }
    }

    // MARK: - Actions

    /// The global shortcut and the main button: reconnect if anything is
    /// released, otherwise disconnect every external display.
    public func toggleAll() {
        refresh()
        if released.isEmpty { disconnectAll() } else { reconnectAll() }
    }

    public func disconnectAll() {
        if isMirroring { _ = control.setMirroring(false) }
        for display in control.onlineDisplays() where !display.isBuiltin && display.isActive {
            disconnectWithoutRefresh(display)
        }
        refresh()
    }

    public func reconnectAll() {
        for id in preferences.releasedDisplays.keys {
            _ = control.setEnabled(true, displayID: id)
        }
        // Anything that failed to come back has most likely been unplugged
        // since. Forget it rather than show a stale entry forever.
        preferences.releasedDisplays = [:]
        refresh()
    }

    public func disconnect(displayID: UInt32) {
        guard let display = control.onlineDisplays().first(where: { $0.id == displayID }) else { return }
        disconnectWithoutRefresh(display)
        refresh()
    }

    public func reconnect(displayID: UInt32) {
        _ = control.setEnabled(true, displayID: displayID)
        var stored = preferences.releasedDisplays
        stored[displayID] = nil
        preferences.releasedDisplays = stored
        refresh()
    }

    public func setMirroring(_ isOn: Bool) {
        _ = control.setMirroring(isOn)
        refresh()
    }

    public func dismissAlert() {
        alert = nil
    }

    private func disconnectWithoutRefresh(_ display: ConnectedDisplay) {
        // Never turn off the last active screen, for example with the lid
        // closed: there would be nothing left to see the Mac on.
        let otherActive = control.onlineDisplays().contains { $0.isActive && $0.id != display.id }
        guard otherActive else {
            alert = .onlyActiveDisplay(name: display.name)
            return
        }
        if control.setEnabled(false, displayID: display.id) {
            var stored = preferences.releasedDisplays
            stored[display.id] = display.name
            preferences.releasedDisplays = stored
        } else {
            alert = .disconnectRefused(name: display.name)
        }
    }

    // MARK: - Lifecycle

    /// Run once at launch. If the last run ended with a display off, bring it back.
    public func recoverAtLaunch() {
        reconnectAll()
    }

    /// Run when the app quits. Every display comes back and mirroring stops.
    public func shutdown() {
        reconnectAll()
        if isMirroring { setMirroring(false) }
    }

    // MARK: - Container text

    /// What the menu's container shows for this tool, in either layout.
    public var toolSummary: ToolSummary {
        if let only = released.first, released.count == 1 {
            return ToolSummary(
                status: "\(only.name) released",
                headline: "\(only.name) released",
                detail: "Everything is on the built-in screen"
            )
        }
        if !released.isEmpty {
            return ToolSummary(
                status: "\(released.count) displays released",
                headline: "\(released.count) displays released",
                detail: "Everything is on the built-in screen"
            )
        }
        if isMirroring {
            return ToolSummary(
                status: "Mirroring to Built-in",
                headline: "Mirroring to Built-in",
                detail: "The fallback is on"
            )
        }
        if externalDisplays.isEmpty {
            return ToolSummary(
                status: "No external displays",
                headline: "No external displays",
                detail: "Nothing to disconnect yet"
            )
        }
        return ToolSummary(
            status: "\(displays.count) connected",
            headline: "\(displays.count) displays connected",
            detail: "Nothing released"
        )
    }
}
