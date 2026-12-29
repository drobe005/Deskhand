import SwiftUI

/// The orange box a tool uses to say something went differently than asked:
/// a partial resize, a missing macOS feature, a mode the keyboard can't show.
/// One view so all three tools draw it alike, as in Figma sections 3 to 5.
struct WarningBanner: View {
    let message: String

    private enum Metrics {
        static let padding: CGFloat = 8
        static let cornerRadius: CGFloat = 6
        static let tintOpacity = 0.12
    }

    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.caption)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Metrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
                    .fill(Color.orange.opacity(Metrics.tintOpacity))
            )
            .accessibilityLabel("Warning: \(message)")
    }
}
