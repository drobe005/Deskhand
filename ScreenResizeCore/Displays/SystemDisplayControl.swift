import AppKit
import CoreGraphics

/// `SLSConfigureDisplayEnabled` is the private call macOS itself uses to take a
/// display offline without unplugging it. Looked up at run time so the app
/// still launches, with disconnecting turned off, if a future macOS removes it.
private typealias ConfigureDisplayEnabledFunction =
    @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Bool) -> CGError

private let configureDisplayEnabled: ConfigureDisplayEnabledFunction? = {
    let candidates: [(path: String, symbol: String)] = [
        ("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", "SLSConfigureDisplayEnabled"),
        ("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", "CGSConfigureDisplayEnabled"),
    ]
    for candidate in candidates {
        guard let handle = dlopen(candidate.path, RTLD_NOW),
              let symbol = dlsym(handle, candidate.symbol) else { continue }
        return unsafeBitCast(symbol, to: ConfigureDisplayEnabledFunction.self)
    }
    return nil
}()

/// The real display control, carried over from Unplug.
///
/// Every change is made `.forSession`: it lasts until logout and is never
/// written to disk, so a restart always brings every display back.
@MainActor
public final class SystemDisplayControl: DisplayControlling {

    public var onConfigurationChange: (() -> Void)?

    private var observer: NSObjectProtocol?

    public init() {
        // Posted when a display is connected, removed, enabled, disabled or
        // rearranged. Delivered on the main queue, which is the main actor.
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onConfigurationChange?() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    public var isSoftDisconnectAvailable: Bool { configureDisplayEnabled != nil }

    public func onlineDisplays() -> [ConnectedDisplay] {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return ids.prefix(Int(count)).map { id in
            ConnectedDisplay(
                id: id,
                name: name(for: id),
                isBuiltin: CGDisplayIsBuiltin(id) != 0,
                isActive: CGDisplayIsActive(id) != 0,
                isMirrored: CGDisplayIsInMirrorSet(id) != 0
                    && CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay
            )
        }
    }

    public func setEnabled(_ enabled: Bool, displayID: UInt32) -> Bool {
        guard let configure = configureDisplayEnabled else { return false }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return false }
        guard configure(config, displayID, enabled) == .success else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        return CGCompleteDisplayConfiguration(config, .forSession) == .success
    }

    public func setMirroring(_ isOn: Bool) -> Bool {
        let displays = onlineDisplays()
        guard let builtin = displays.first(where: \.isBuiltin) else { return false }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return false }
        for external in displays where !external.isBuiltin {
            CGConfigureDisplayMirrorOfDisplay(
                config, external.id, isOn ? builtin.id : kCGNullDirectDisplay)
        }
        return CGCompleteDisplayConfiguration(config, .forSession) == .success
    }

    private func name(for id: CGDirectDisplayID) -> String {
        let screenNumberKey = NSDeviceDescriptionKey("NSScreenNumber")
        if let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[screenNumberKey] as? NSNumber)?.uint32Value == id
        }) {
            return screen.localizedName
        }
        return CGDisplayIsBuiltin(id) != 0 ? "Built-in Display" : "Display \(id)"
    }
}
