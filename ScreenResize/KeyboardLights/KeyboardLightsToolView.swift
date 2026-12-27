import AppKit
import SwiftUI
import ScreenResizeCore

/// The Keyboard Lights tool's controls, rebuilt from KeyBeat's `ControlPanel`.
///
/// One view for both layouts. Tabbed shows every control; a Stacked card keeps
/// the sliders behind "Fine-tune", which opens in place.
struct KeyboardLightsToolView: View {

    @EnvironmentObject private var model: KeyboardLightsModel
    @Environment(\.menuLayout) private var layout
    @State private var isFineTuning = false

    var body: some View {
        VStack(alignment: .leading, spacing: LightsMetrics.spacing) {
            if !model.isEnabled {
                note("Turning this on asks macOS for permission to hear system audio. "
                     + "Audio is analysed on your Mac and never leaves it.")
            } else {
                switch model.problem {
                case .keyboardNotFound:
                    note("Plug in your Keychron with the USB cable. "
                         + "Lighting control does not work over Bluetooth.")
                case .cannotHearAudio(let reason):
                    note("Allow this app under System Settings, Privacy & Security, "
                         + "Screen & System Audio Recording.")
                        .help(reason)
                    Button("Open Privacy Settings…") { PrivacySettings.openAudioRecording() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                case nil:
                    controls
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var controls: some View {
        SpectrumMeterView(meter: model.meter)

        Picker("Mode", selection: Binding(get: { model.mode }, set: { model.setMode($0) })) {
            ForEach(LightMode.allCases) { mode in
                Text(mode.title).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()

        if model.isResting {
            note("Your keyboard is on its normal lighting. It takes over again when music starts.")
        }

        if model.isVisualizerFallingBack {
            Label("This keyboard can't show bars on its keys, so it's pulsing instead.",
                  systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
                .padding(LightsMetrics.bannerPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: LightsMetrics.bannerCornerRadius, style: .continuous)
                        .fill(Color.orange.opacity(0.12))
                )
        }

        switch layout {
        case .tabbed:
            fineTuning
        case .stacked:
            Button {
                isFineTuning.toggle()
            } label: {
                HStack {
                    Text("Fine-tune")
                    Spacer()
                    Image(systemName: isFineTuning ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isFineTuning ? "Expanded" : "Collapsed")

            if isFineTuning { fineTuning }
        }
    }

    @ViewBuilder
    private var fineTuning: some View {
        note(model.mode.blurb)

        if model.mode == .visualizer {
            HStack {
                Text("Colours")
                Spacer()
                Picker("Colours", selection: Binding(get: { model.theme }, set: { model.setTheme($0) })) {
                    ForEach(BarTheme.allCases) { theme in
                        Text(theme.rawValue).tag(theme)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            .controlSize(.small)
        }

        LightsSlider(title: "Smoothness", value: model.smoothness,
                     range: 0...1, set: model.setSmoothness)
        LightsSlider(title: "Beat sensitivity", value: model.sensitivity,
                     range: 0...1, set: model.setSensitivity)
        LightsSlider(title: "Max brightness", value: model.maxBrightness,
                     range: LightsMetrics.maxBrightnessRange, set: model.setMaxBrightness)
        LightsSlider(title: "Brightness when quiet", value: model.idleBrightness,
                     range: LightsMetrics.idleBrightnessRange, set: model.setIdleBrightness)

        HStack {
            Text("Normal lighting when music stops")
            Spacer()
            Toggle("Normal lighting when music stops", isOn: Binding(
                get: { model.restoresWhenQuiet },
                set: { model.setRestoresWhenQuiet($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Sizes and ranges for this tool. Named so no bare number sits in a view.
private enum LightsMetrics {
    static let spacing: CGFloat = 8
    static let bannerPadding: CGFloat = 8
    static let bannerCornerRadius: CGFloat = 6
    static let meterHeight: CGFloat = 46
    static let meterCornerRadius: CGFloat = 6
    static let meterPadding: CGFloat = 5
    static let meterSegments = 12
    static let meterGap: CGFloat = 2
    /// KeyBeat's ranges: the keyboard is never driven fully dark at "max",
    /// and the quiet glow stops well short of full brightness.
    static let maxBrightnessRange: ClosedRange<Double> = 0.2...1
    static let idleBrightnessRange: ClosedRange<Double> = 0...0.6
}

/// A named slider with its value as a percentage.
private struct LightsSlider: View {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let set: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .font(.caption)
            Slider(value: Binding(get: { value }, set: set), in: range)
                .controlSize(.small)
                .accessibilityLabel(title)
        }
    }
}

/// The live spectrum: one bar per band, green at the bottom and red at the top,
/// with a cap that hangs at each bar's recent peak.
///
/// Watches only the meter, so the 20 updates a second redraw this view and
/// nothing else in the menu.
struct SpectrumMeterView: View {

    @ObservedObject var meter: SpectrumMeterModel

    var body: some View {
        Canvas { context, size in
            let bands = meter.bands
            let peaks = meter.peaks
            let rows = LightsMetrics.meterSegments
            let gap = LightsMetrics.meterGap
            let inset = LightsMetrics.meterPadding
            let area = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
            guard !bands.isEmpty else { return }
            let barWidth = (area.width - gap * CGFloat(bands.count - 1)) / CGFloat(bands.count)
            let segmentHeight = (area.height - gap * CGFloat(rows - 1)) / CGFloat(rows)

            for (band, level) in bands.enumerated() {
                let lit = Int((level * Float(rows)).rounded())
                let cap = Int((peaks[band] * Float(rows)).rounded())
                for row in 0..<rows {
                    // Row 0 is the bottom segment.
                    let rect = CGRect(
                        x: area.minX + CGFloat(band) * (barWidth + gap),
                        y: area.maxY - CGFloat(row + 1) * segmentHeight - CGFloat(row) * gap,
                        width: barWidth,
                        height: segmentHeight
                    )
                    let isLit = row < lit || (cap > 0 && row == cap - 1)
                    let color = Self.color(row: row, of: rows)
                    context.fill(Path(rect), with: .color(color.opacity(isLit ? 1 : 0.13)))
                }
            }
        }
        .frame(height: LightsMetrics.meterHeight)
        .background(
            RoundedRectangle(cornerRadius: LightsMetrics.meterCornerRadius, style: .continuous)
                .fill(Color.black)
        )
        .accessibilityHidden(true)
    }

    private static func color(row: Int, of rows: Int) -> Color {
        let position = Double(row) / Double(rows - 1)
        if position > 0.85 { return .red }
        if position > 0.65 { return .yellow }
        return .green
    }
}

/// The on/off switch, shown in the header of the tool's card in both layouts.
struct KeyboardLightsSwitch: View {

    @EnvironmentObject private var model: KeyboardLightsModel

    var body: some View {
        Toggle("Keyboard Lights", isOn: Binding(
            get: { model.isEnabled },
            set: { model.setEnabled($0) }
        ))
        .toggleStyle(.switch)
        .controlSize(.small)
        .labelsHidden()
    }
}

@MainActor
enum PrivacySettings {
    /// Opens System Settings at Screen & System Audio Recording.
    static func openAudioRecording() {
        guard let url = URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        ) else { return }
        NSWorkspace.shared.open(url)
    }
}
