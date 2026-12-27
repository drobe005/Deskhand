import SwiftUI
import ScreenResizeCore

/// The quick picker's content: numbered tiles, picked by digit key or click.
///
/// Like the menu, every label comes from the model. No resolution is formatted
/// or spelled out here.
struct QuickPickerView: View {

    @EnvironmentObject private var model: MenuBarModel
    @FocusState private var isFocused: Bool
    let close: () -> Void

    private enum Layout {
        static let panelWidth: CGFloat = 460
        static let columnCount = 3
        static let spacing: CGFloat = 8
        static let padding: CGFloat = 14
        static let cornerRadius: CGFloat = 14
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch model.state {
            case .permissionRequired:
                message("ScreenResize needs Accessibility access. Open the menu bar icon to grant it.")
            case .noTargetWindow(let reason):
                message(reason)
            case .ready(let snapshot):
                header(snapshot)
                if let failure = model.failureMessage {
                    Label(failure, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: Layout.spacing),
                                   count: Layout.columnCount),
                    spacing: Layout.spacing
                ) {
                    ForEach(model.quickPickTiles()) { tile in
                        QuickPickTileButton(tile: tile) { pick(tile) }
                    }
                }
            }
            Text("Press a number to resize · Esc to close")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
        }
        .padding(Layout.padding)
        .frame(width: Layout.panelWidth)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Layout.cornerRadius,
                                                           style: .continuous))
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onKeyPress(.escape) {
            close()
            return .handled
        }
        .onKeyPress(characters: .decimalDigits) { press in
            guard let number = Int(press.characters),
                  let tile = QuickPicker.tile(forKeyNumber: number, in: model.quickPickTiles())
            else { return .ignored }
            pick(tile)
            return .handled
        }
    }

    private func header(_ snapshot: WindowSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Resize \(snapshot.applicationName)").font(.headline)
            Text(snapshot.currentSizeDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func pick(_ tile: QuickPickTile) {
        if model.applyFromQuickPicker(tile.option) { close() }
    }
}

private struct QuickPickTileButton: View {
    let tile: QuickPickTile
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 8) {
                Text(tile.keyNumber.map(String.init) ?? " ")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .frame(width: 18, height: 18)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .opacity(tile.keyNumber == nil ? 0 : 1)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if tile.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundStyle(.yellow)
                        }
                        Text(tile.option.resolution.name)
                            .font(.callout.weight(.medium))
                            .monospacedDigit()
                    }
                    if tile.option.exceedsDisplay {
                        Text("Fills display")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovered ? AnyShapeStyle(Color.accentColor.opacity(0.25))
                                    : AnyShapeStyle(.quinary))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(tile.option.menuLabel)
        .accessibilityHint(tile.keyNumber.map { "Press \($0)" } ?? "")
    }
}
