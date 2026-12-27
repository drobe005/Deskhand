import Foundation

/// One display macOS currently reports as online.
///
/// A plain value, so the Displays model can be tested against a made-up
/// arrangement on a Mac with one screen.
public struct ConnectedDisplay: Identifiable, Equatable, Sendable {
    /// The CoreGraphics display ID.
    public let id: UInt32
    public let name: String
    public let isBuiltin: Bool
    /// Drawing its own picture, as opposed to asleep or mirroring another.
    public let isActive: Bool
    /// Showing a copy of another display.
    public let isMirrored: Bool

    public init(id: UInt32, name: String, isBuiltin: Bool, isActive: Bool, isMirrored: Bool) {
        self.id = id
        self.name = name
        self.isBuiltin = isBuiltin
        self.isActive = isActive
        self.isMirrored = isMirrored
    }
}

/// A display this app turned off.
///
/// Once a display is disabled it drops out of the online list, so its ID and
/// name are remembered in order to offer Reconnect later.
public struct ReleasedDisplay: Identifiable, Equatable, Sendable {
    public let id: UInt32
    public let name: String

    public init(id: UInt32, name: String) {
        self.id = id
        self.name = name
    }
}

/// Everything the Displays tool asks of the system.
///
/// Behind a protocol for the same reason the Accessibility layer is: tests
/// must never turn a real monitor off.
@MainActor
public protocol DisplayControlling: AnyObject {
    /// False when the private disconnect call is missing on this macOS. The
    /// tool then offers mirroring only.
    var isSoftDisconnectAvailable: Bool { get }

    /// Every display macOS reports as online. Released displays are not in it.
    func onlineDisplays() -> [ConnectedDisplay]

    /// Turns a display on or off for this login session. Returns whether macOS
    /// accepted the change.
    func setEnabled(_ enabled: Bool, displayID: UInt32) -> Bool

    /// Mirrors every external display to the built-in one, or stops. Returns
    /// whether macOS accepted the change.
    func setMirroring(_ isOn: Bool) -> Bool

    /// Called on the main actor whenever the display arrangement changes.
    var onConfigurationChange: (() -> Void)? { get set }
}
