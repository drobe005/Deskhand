import Foundation
import IOKit.hid

/// A Keychron keyboard, driven over its VIA raw-HID interface.
///
/// This is the main-actor face of the keyboard. It holds no USB state: every
/// call is handed to `KeychronHID`, which does the work on its own serial
/// queue, and results come back here as callbacks.
@MainActor
public final class KeychronKeyboard: KeyboardLighting {

    public var onConnectionChange: ((String?) -> Void)?
    public var onBarsSupportChange: ((Bool) -> Void)?

    private let queue = DispatchQueue(label: "deskhand.lights.hid", qos: .userInteractive)
    private let hid: KeychronHID
    private let preferences: PreferencesStore

    public init(preferences: PreferencesStore = PreferencesStore()) {
        self.preferences = preferences
        hid = KeychronHID(queue: queue, preferences: preferences)
        hid.onConnectionChange = { [weak self] name in
            Task { @MainActor in self?.onConnectionChange?(name) }
        }
        hid.onBarsSupportChange = { [weak self] canShowBars in
            Task { @MainActor in self?.onBarsSupportChange?(canShowBars) }
        }
    }

    public func open() {
        queue.async { [hid] in hid.open(recoveryOnly: false) }
    }

    public func close() {
        queue.async { [hid] in hid.close() }
    }

    public func recover() {
        guard preferences.savedKeyboardLighting != nil else { return }
        queue.async { [hid] in hid.open(recoveryOnly: true) }
    }

    public func setTheme(_ theme: BarTheme) {
        queue.async { [hid] in hid.theme = theme }
    }

    public func setDriving(_ isDriving: Bool) {
        queue.async { [hid] in hid.isDriving = isDriving }
    }

    public func show(brightness: UInt8, hue: UInt8, saturation: UInt8) {
        queue.async { [hid] in hid.show(brightness: brightness, hue: hue, saturation: saturation) }
    }

    public func showBars(_ bands: [Float], peaks: [Float], brightness: UInt8) {
        queue.async { [hid] in hid.showBars(bands, peaks: peaks, brightness: brightness) }
    }

    public func restore() {
        queue.async { [hid] in hid.restore() }
    }

    public func restoreAndWait() {
        // Safe from the main thread: nothing on the HID queue waits for main.
        queue.sync { hid.restore() }
    }
}

/// The USB side, carried over from KeyBeat's `Keyboard`.
///
/// Talks to the keyboard over VIA raw HID (usage page 0xFF60, usage 0x61), the
/// same channel Keychron Launcher uses. Every change uses VIA's "set value"
/// command, which does NOT save to the keyboard's memory, so unplugging the
/// keyboard always brings back its normal lighting.
///
/// Confined to one serial queue. Every method, every property and every HID
/// callback runs on `queue` and nowhere else, which is what makes the
/// `@unchecked Sendable` true.
private final class KeychronHID: @unchecked Sendable {

    struct Lighting: Equatable {
        var brightness: UInt8 = 0
        var effect: UInt8 = 0
        var speed: UInt8 = 0
        var hue: UInt8 = 0
        var sat: UInt8 = 0
    }

    private enum Cmd {
        static let getValue: UInt8 = 0x08
        static let setValue: UInt8 = 0x07
        static let rgbMatrixChannel: UInt8 = 0x03
        static let brightness: UInt8 = 0x01
        static let effect: UInt8 = 0x02
        static let speed: UInt8 = 0x03
        static let color: UInt8 = 0x04
        static let solidColorEffect: UInt8 = 0x01
    }

    // Per-key bars: Keychron's own 0xA8 lighting commands, which Launcher's
    // "Per-key RGB" and "Mixed RGB" use.
    private enum KC {
        static let rgb: UInt8 = 0xA8
        static let getLedCount: UInt8 = 0x05
        static let getType: UInt8 = 0x07, setType: UInt8 = 0x08
        static let getColors: UInt8 = 0x09, setColors: UInt8 = 0x0A
        static let getRegions: UInt8 = 0x0C, setRegions: UInt8 = 0x0D
        static let getEffects: UInt8 = 0x0E, setEffects: UInt8 = 0x0F
        static let reactiveEffect: UInt8 = 18   // keys stay dark, flash when typed
        static let perKeyEffect: UInt8 = 23
        static let mixedEffect: UInt8 = 24
    }

    private static let reportLength = 32

    /// Called on the HID queue with the keyboard's name, or nil when it goes.
    var onConnectionChange: ((String?) -> Void)?
    /// Called on the HID queue when `canShowBars` changes.
    var onBarsSupportChange: ((Bool) -> Void)?

    /// Whether the tool is running. See `KeyboardLighting.setDriving`.
    var isDriving = false

    /// Colour scheme for the bars. Changing it repaints the keys on the next frame.
    var theme: BarTheme = .classic { didSet { if theme != oldValue { barsActive = false } } }

    private let queue: DispatchQueue
    private let preferences: PreferencesStore
    private var manager: IOHIDManager?
    /// True while the connection exists only to undo a crashed run's lighting.
    private var isRecoveryOnly = false
    private var device: IOHIDDevice?
    private var name: String?

    /// The lighting the keyboard had before it was touched, so it can be put back.
    private var original: Lighting?
    private var partial = Lighting()
    private var received = Set<UInt8>()

    private var takenOver = false
    private var sentBrightness = -1
    private var sentHue = -1
    private var sentSat = -1

    /// True once this keyboard is known to draw bars and its per-key settings
    /// are backed up.
    private var supportsBars = false
    private var pending: [[UInt8]] = []          // backup requests still waiting for an answer
    private var restorePackets: [[UInt8]] = []   // commands that put the per-key settings back
    private var barsActive = false
    private var barsUsed = false
    private var sentRegions: [UInt8] = []
    private var failedWrites = 0
    private var lastWriteErrorLog = Date.distantPast
    private var reportedCanShowBars = false

    private var isReady: Bool { device != nil && original != nil }

    init(queue: DispatchQueue, preferences: PreferencesStore) {
        self.queue = queue
        self.preferences = preferences
    }

    /// Starts looking for a keyboard. With `recoveryOnly`, lets go again as
    /// soon as a keyboard left mid-show has been put right.
    func open(recoveryOnly: Bool) {
        if manager != nil {
            // Already looking. A full open outranks a recovery-only one.
            if !recoveryOnly { isRecoveryOnly = false }
            return
        }
        isRecoveryOnly = recoveryOnly
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = manager
        let match: [String: Any] = [
            kIOHIDVendorIDKey: 0x3434,          // Keychron
            kIOHIDPrimaryUsagePageKey: 0xFF60,  // VIA raw HID
            kIOHIDPrimaryUsageKey: 0x61,
        ]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)

        // This object lives as long as the app, so an unretained pointer is safe.
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            Unmanaged<KeychronHID>.fromOpaque(context!).takeUnretainedValue().attach(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            Unmanaged<KeychronHID>.fromOpaque(context!).takeUnretainedValue().detach(device)
        }, context)
        IOHIDManagerRegisterInputReportCallback(manager, { context, _, _, _, _, report, length in
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            Unmanaged<KeychronHID>.fromOpaque(context!).takeUnretainedValue().handleResponse(bytes)
        }, context)

        // Callbacks arrive on the HID queue, not the main run loop as in KeyBeat.
        IOHIDManagerSetDispatchQueue(manager, queue)
        let opened = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if opened != kIOReturnSuccess {
            appLog(String(format: "ERROR could not open the keyboard connection (IOReturn 0x%08x)",
                          UInt32(bitPattern: opened)))
        }
        // Closed once cancellation has finished, which is the only safe time.
        IOHIDManagerSetCancelHandler(manager) {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        IOHIDManagerActivate(manager)
    }

    /// Puts the keyboard back, then stops looking. A manager that has been
    /// cancelled cannot be used again, so `open` makes a new one.
    func close() {
        guard let manager else { return }
        restore()
        IOHIDManagerCancel(manager)
        self.manager = nil
        isRecoveryOnly = false
        if device != nil {
            appLog("let go of the keyboard")
            device = nil
            name = nil
            original = nil
            takenOver = false
            supportsBars = false
            pending = []
            onConnectionChange?(nil)
            reportBarsSupport()
        }
    }

    private func attach(_ newDevice: IOHIDDevice) {
        guard device == nil else { return }
        device = newDevice
        name = IOHIDDeviceGetProperty(newDevice, kIOHIDProductKey as CFString) as? String
            ?? "Keychron keyboard"
        original = nil
        partial = Lighting()
        received = []
        takenOver = false
        supportsBars = false; pending = []; restorePackets = []; barsActive = false; barsUsed = false
        appLog("connected \(name ?? "?")")

        if let saved = preferences.savedKeyboardLighting.flatMap(Self.lighting(from:)) {
            // A previous run was killed before it could restore. Trust what it
            // saved, not the half-changed state the keyboard is in now.
            original = saved
            takenOver = true
            appLog("using saved original lighting \(saved)")
            if let packets = preferences.savedKeyboardPerKeyPackets {
                restorePackets = packets
                supportsBars = true
                barsUsed = true
            } else {
                send([KC.rgb, KC.getLedCount])
            }
            // Launch recovery: with the tool off there is nothing else that
            // would ever put the keyboard back, so do it now.
            if !isDriving { restore() }
            if isRecoveryOnly { close(); return }
        } else {
            // Nothing to put right on this keyboard after all.
            if isRecoveryOnly { close(); return }
            send([KC.rgb, KC.getLedCount])
            // Ask for the current lighting so it can be restored later.
            for id in [Cmd.brightness, Cmd.effect, Cmd.speed, Cmd.color] {
                send([Cmd.getValue, Cmd.rgbMatrixChannel, id])
            }
        }
        onConnectionChange?(name)
        reportBarsSupport()

        // The keyboard should answer within milliseconds. If it has not, say so.
        queue.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.device === newDevice else { return }
            if self.original == nil {
                appLog("ERROR keyboard did not report its current lighting; the app will not change it")
            }
            if !self.pending.isEmpty {
                appLog("ERROR keyboard did not answer \(self.pending.count) per-key backup requests")
            }
        }
    }

    private func detach(_ oldDevice: IOHIDDevice) {
        guard oldDevice === device else { return }
        appLog("disconnected")
        device = nil
        name = nil
        original = nil
        takenOver = false
        supportsBars = false
        onConnectionChange?(nil)
        reportBarsSupport()
    }

    private func reportBarsSupport() {
        let canShowBars = isReady && supportsBars
        guard canShowBars != reportedCanShowBars else { return }
        reportedCanShowBars = canShowBars
        onBarsSupportChange?(canShowBars)
    }

    /// Answers to the 0xA8 commands: first the LED count, then the backup of
    /// the per-key settings.
    private func handleKeychronResponse(_ r: [UInt8]) {
        if r[1] == KC.getLedCount, pending.isEmpty, !supportsBars {
            guard Int(r[3]) == KeyLayout.ledCount, (name ?? "").contains("K2 HE") else {
                appLog("per-key bars not available for this keyboard (\(r[3]) LEDs)")
                return
            }
            pending.append([KC.rgb, KC.getType])
            for start in stride(from: 0, to: KeyLayout.ledCount, by: 9) {
                pending.append([KC.rgb, KC.getColors, UInt8(start), UInt8(min(9, KeyLayout.ledCount - start))])
            }
            for start in stride(from: 0, to: KeyLayout.ledCount, by: 28) {
                pending.append([KC.rgb, KC.getRegions, UInt8(start), UInt8(min(28, KeyLayout.ledCount - start))])
            }
            for region: UInt8 in 0..<2 {
                pending.append([KC.rgb, KC.getEffects, region, 0, 3])
                pending.append([KC.rgb, KC.getEffects, region, 3, 2])
            }
            pending.forEach { send($0) }
            return
        }
        guard let req = pending.first, req[1] == r[1] else { return }
        pending.removeFirst()
        switch req[1] {
        case KC.getType:
            restorePackets.append([KC.rgb, KC.setType, r[3]])
        case KC.getColors:
            restorePackets.append([KC.rgb, KC.setColors, req[2], req[3]] + r[3..<(3 + Int(req[3]) * 3)])
        case KC.getRegions:
            restorePackets.append([KC.rgb, KC.setRegions, req[2], req[3]] + r[3..<(3 + Int(req[3]))])
        case KC.getEffects:
            restorePackets.append([KC.rgb, KC.setEffects, req[2], req[3], req[4]] + r[3..<(3 + Int(req[4]) * 8)])
        default: break
        }
        if pending.isEmpty {
            supportsBars = true
            appLog("per-key bars available; backed up per-key settings (\(restorePackets.count) packets)")
            reportBarsSupport()
        }
    }

    private func handleResponse(_ r: [UInt8]) {
        if r.count >= Self.reportLength, r[0] == KC.rgb { handleKeychronResponse(r); return }
        guard original == nil, r.count >= 5, r[0] == Cmd.getValue, r[1] == Cmd.rgbMatrixChannel else { return }
        switch r[2] {
        case Cmd.brightness: partial.brightness = r[3]
        case Cmd.effect: partial.effect = r[3]
        case Cmd.speed: partial.speed = r[3]
        case Cmd.color: partial.hue = r[3]; partial.sat = r[4]
        default: return
        }
        received.insert(r[2])
        if received.count == 4 {
            original = partial
            appLog("saved original lighting \(partial)")
            reportBarsSupport()
        }
    }

    @discardableResult
    private func send(_ bytes: [UInt8]) -> Bool {
        guard let device else { return false }
        var report = [UInt8](repeating: 0, count: Self.reportLength)
        for (i, byte) in bytes.enumerated() { report[i] = byte }
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, &report, Self.reportLength)
        if result == kIOReturnSuccess {
            if failedWrites > 0 {
                appLog("keyboard writes working again after \(failedWrites) failed")
                failedWrites = 0
            }
            return true
        }
        // Frames go out 40 times a second, so report the first failure and
        // then at most every 5 seconds.
        failedWrites += 1
        let now = Date()
        if failedWrites == 1 || now.timeIntervalSince(lastWriteErrorLog) > 5 {
            lastWriteErrorLog = now
            let command = bytes.prefix(2).map { String(format: "%02x", $0) }.joined(separator: " ")
            appLog(String(format: "ERROR keyboard write failed (IOReturn 0x%08x, command %@, %d failed so far)",
                          UInt32(bitPattern: result), command, failedWrites))
        }
        return false
    }

    /// Push one frame of lighting. Only sends what actually changed.
    func show(brightness: UInt8, hue: UInt8, saturation: UInt8) {
        guard isReady else { return }
        takeOverIfNeeded()
        if barsActive { barsActive = false; sentBrightness = -1; sentHue = -1 }
        if sentBrightness < 0 {
            send([Cmd.setValue, Cmd.rgbMatrixChannel, Cmd.effect, Cmd.solidColorEffect])
        }
        if Int(hue) != sentHue || Int(saturation) != sentSat {
            send([Cmd.setValue, Cmd.rgbMatrixChannel, Cmd.color, hue, saturation])
            sentHue = Int(hue); sentSat = Int(saturation)
        }
        if Int(brightness) != sentBrightness { // every step, so slow fades don't look stepped
            send([Cmd.setValue, Cmd.rgbMatrixChannel, Cmd.brightness, brightness])
            sentBrightness = Int(brightness)
        }
    }

    private func takeOverIfNeeded() {
        guard !takenOver, let o = original else { return }
        preferences.savedKeyboardLighting = [o.brightness, o.effect, o.speed, o.hue, o.sat]
        takenOver = true
        sentBrightness = -1; sentHue = -1; sentSat = -1
    }

    /// Draw spectrum bars on the keys: each of the 16 key columns is a bar,
    /// rows are the LED segments. `bands` are 0...1, low → high frequency.
    func showBars(_ bands: [Float], peaks: [Float], brightness: UInt8) {
        guard isReady, supportsBars, bands.count == KeyLayout.bandCount, peaks.count == bands.count else { return }
        takeOverIfNeeded()
        if !barsActive {
            if !barsUsed { preferences.savedKeyboardPerKeyPackets = restorePackets; barsUsed = true }
            // 1. Paint every key its fixed meter color (green at the bottom, red at the top).
            send([KC.rgb, KC.setType, 0])
            for start in stride(from: 0, to: KeyLayout.ledCount, by: 9) {
                let n = min(9, KeyLayout.ledCount - start)
                var packet: [UInt8] = [KC.rgb, KC.setColors, UInt8(start), UInt8(n)]
                for led in start..<(start + n) {
                    let c = theme.color(row: KeyLayout.keys[led].row, band: KeyLayout.keys[led].band)
                    packet += [c.hue, c.sat, 255]
                }
                send(packet)
            }
            // 2. Two groups of keys: group 0 shows its color, group 1 stays dark
            //    (and flashes white when typed).
            let time: [UInt8] = [0x88, 0x13, 0, 0]
            let none = [UInt8](repeating: 0, count: 8)
            send([KC.rgb, KC.setEffects, 0, 0, 3] + [KC.perKeyEffect, 0, 255, 127] + time + none + none)
            send([KC.rgb, KC.setEffects, 0, 3, 2] + none + none)
            if let u = theme.unlit {
                send([KC.rgb, KC.setEffects, 1, 0, 3] + [Cmd.solidColorEffect, u.hue, u.sat, 127] + time + none + none)
            } else {
                send([KC.rgb, KC.setEffects, 1, 0, 3] + [KC.reactiveEffect, 0, 0, 255] + time + none + none)
            }
            send([KC.rgb, KC.setEffects, 1, 3, 2] + none + none)
            sentRegions = []
            send([Cmd.setValue, Cmd.rgbMatrixChannel, Cmd.effect, KC.mixedEffect])
            barsActive = true
            sentBrightness = -1
        }

        // 3. Each frame, just say which keys are lit.
        let segments = bands.map { Int(($0 * Float(KeyLayout.rows)).rounded()) }
        // Peak cap: one key that hangs at the highest point a bar recently reached.
        let caps = peaks.map { Int(($0 * Float(KeyLayout.rows)).rounded()) }
        let spaceLit = KeyLayout.spaceBands.contains { segments[$0] >= 1 || caps[$0] == 1 }
        var regions = [UInt8](repeating: 1, count: KeyLayout.ledCount)
        for (i, key) in KeyLayout.keys.enumerated() {
            let height = KeyLayout.rows - key.row
            let lit = i == KeyLayout.spaceIndex
                ? spaceLit
                : (segments[key.band] >= height || caps[key.band] == height)
            regions[i] = lit ? 0 : 1
        }
        for start in stride(from: 0, to: KeyLayout.ledCount, by: 28) {
            let end = min(start + 28, KeyLayout.ledCount)
            if sentRegions.count == regions.count, sentRegions[start..<end] == regions[start..<end] { continue }
            send([KC.rgb, KC.setRegions, UInt8(start), UInt8(end - start)] + regions[start..<end])
        }
        sentRegions = regions

        if abs(Int(brightness) - sentBrightness) >= 2 {
            send([Cmd.setValue, Cmd.rgbMatrixChannel, Cmd.brightness, brightness])
            sentBrightness = Int(brightness)
        }
    }

    /// Put the keyboard back exactly how it was.
    func restore() {
        guard takenOver, let o = original else { return }
        if barsUsed { restorePackets.forEach { send($0) } }
        barsActive = false
        barsUsed = false
        send([Cmd.setValue, Cmd.rgbMatrixChannel, Cmd.effect, o.effect])
        send([Cmd.setValue, Cmd.rgbMatrixChannel, Cmd.speed, o.speed])
        send([Cmd.setValue, Cmd.rgbMatrixChannel, Cmd.color, o.hue, o.sat])
        send([Cmd.setValue, Cmd.rgbMatrixChannel, Cmd.brightness, o.brightness])
        takenOver = false
        sentBrightness = -1
        // The crash-safe copy has done its job.
        preferences.savedKeyboardLighting = nil
        preferences.savedKeyboardPerKeyPackets = nil
        appLog("restored original lighting \(o)")
    }

    private static func lighting(from bytes: [UInt8]) -> Lighting? {
        guard bytes.count == 5 else { return nil }
        return Lighting(brightness: bytes[0], effect: bytes[1], speed: bytes[2], hue: bytes[3], sat: bytes[4])
    }
}
