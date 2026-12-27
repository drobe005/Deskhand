import KeyboardShortcuts
import SwiftUI
import ScreenResizeCore

/// The Settings window. Tabs arrive alongside the features they configure.
struct SettingsView: View {

    @EnvironmentObject private var model: MenuBarModel

    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            FavoritesSettingsView()
                .tabItem { Label("Favorites", systemImage: "star") }
            PresetSizesSettingsView()
                .tabItem { Label("Preset Sizes", systemImage: "list.bullet.rectangle") }
            CustomSizesSettingsView()
                .tabItem { Label("Custom Sizes", systemImage: "plus.rectangle") }
            ShortcutsSettingsView()
                .tabItem { Label("Shortcuts", systemImage: "command") }
        }
        .frame(width: 460)
        .scenePadding()
        .onAppear { ActivationPolicyCoordinator.shared.windowDidAppear() }
        .onDisappear { ActivationPolicyCoordinator.shared.windowDidDisappear() }
    }
}

private struct GeneralSettingsView: View {

    @EnvironmentObject private var model: MenuBarModel
    @EnvironmentObject private var shell: ShellModel
    @EnvironmentObject private var lifecycle: AppLifecycle

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    ForEach(MenuLayout.allCases) { layout in
                        MenuLayoutChoice(
                            layout: layout,
                            isSelected: shell.layout == layout
                        ) { shell.setLayout(layout) }
                    }
                }
                .padding(.vertical, 4)

                Toggle(isOn: Binding(
                    get: { shell.opensCollapsed },
                    set: { shell.setOpensCollapsed($0) }
                )) {
                    Text("Open with tools collapsed")
                    Text("Stacked layout only. Click a tool to expand it.")
                }
                .disabled(shell.layout != .stacked)
            } header: {
                Text("Menu layout")
            } footer: {
                Text("Change this any time. Both layouts have the same controls.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section {
                ForEach(Tool.allCases) { tool in
                    Toggle(isOn: Binding(
                        get: { shell.isToolEnabled(tool) },
                        set: { lifecycle.setTool(tool, enabled: $0) }
                    )) {
                        Label(tool.title, systemImage: tool.symbolName)
                    }
                }
            } header: {
                Text("Tools in the menu")
            } footer: {
                Text("A tool that is off is hidden from the menu and does not run. "
                     + "Its shortcuts stop working, and turning off Displays reconnects every display.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { model.launchesAtLogin },
                    set: { model.setLaunchesAtLogin($0) }
                ))
                .disabled(!model.launchAtLoginAvailability.isAvailable)

                if case .unavailable(let reason) = model.launchAtLoginAvailability {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.launchAtLoginNeedsApproval {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("macOS is waiting for you to allow ScreenResize in Login Items.",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Open Login Items Settings…") { model.openLoginItemsSettings() }
                    }
                }
                if let error = model.launchAtLoginError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// One selectable layout: a small diagram of the menu, a radio mark and a caption.
private struct MenuLayoutChoice: View {

    let layout: MenuLayout
    let isSelected: Bool
    let select: () -> Void

    private enum Metrics {
        static let cornerRadius: CGFloat = 8
        static let thumbnailWidth: CGFloat = 96
        static let thumbnailHeight: CGFloat = 64
        static let blockCornerRadius: CGFloat = 3
    }

    var body: some View {
        Button(action: select) {
            VStack(spacing: 6) {
                thumbnail
                HStack(spacing: 6) {
                    Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                        .foregroundStyle(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
                    Text(layout.title)
                }
                Text(layout.caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.1)) : AnyShapeStyle(.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
                    .strokeBorder(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
                                  lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(layout.title), \(layout.caption)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// A diagram of the layout: three bars for Stacked, a tab strip over one
    /// block for Tabbed.
    private var thumbnail: some View {
        VStack(spacing: 4) {
            switch layout {
            case .stacked:
                ForEach(0..<Tool.allCases.count, id: \.self) { _ in block }
            case .tabbed:
                block.frame(height: 10)
                block
            }
        }
        .padding(6)
        .frame(width: Metrics.thumbnailWidth, height: Metrics.thumbnailHeight)
        .background(
            RoundedRectangle(cornerRadius: Metrics.cornerRadius - 2, style: .continuous)
                .fill(.quinary)
        )
        .accessibilityHidden(true)
    }

    private var block: some View {
        RoundedRectangle(cornerRadius: Metrics.blockCornerRadius, style: .continuous)
            .fill(.tertiary)
    }
}

/// Starring lives here rather than in the menu: a MenuBarExtra submenu row is a
/// Button, and giving it a second tap target for the star is both awkward to
/// build and undiscoverable to use.
private struct FavoritesSettingsView: View {

    @EnvironmentObject private var model: MenuBarModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Starred sizes are pinned to the top of the menu.")
                .font(.caption)
                .foregroundStyle(.secondary)

            List {
                ForEach(model.allResolutions) { resolution in
                    Toggle(isOn: Binding(
                        get: { model.isFavorite(resolution) },
                        set: { _ in model.toggleFavorite(resolution) }
                    )) {
                        Text(resolution.label.map { "\(resolution.name) — \($0)" }
                             ?? resolution.name)
                    }
                }
            }
            .frame(height: 320)
        }
        .scenePadding()
    }
}

/// Lets the user thin out the built-in preset list. A hidden preset is still
/// applied by a shortcut or Favorites entry that names it — this only controls
/// whether it appears under "Preset Sizes" in the menu.
private struct PresetSizesSettingsView: View {

    @EnvironmentObject private var model: MenuBarModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Choose which preset sizes appear in the menu.")
                .font(.caption)
                .foregroundStyle(.secondary)

            List {
                ForEach(ResolutionCatalog.all) { resolution in
                    Toggle(isOn: Binding(
                        get: { model.isPresetVisible(resolution) },
                        set: { _ in model.togglePresetVisibility(resolution) }
                    )) {
                        Text(resolution.label.map { "\(resolution.name) — \($0)" }
                             ?? resolution.name)
                    }
                }
            }
            .frame(height: 320)
        }
        .scenePadding()
    }
}

private struct CustomSizesSettingsView: View {

    @EnvironmentObject private var model: MenuBarModel

    @State private var widthText = ""
    @State private var heightText = ""
    @State private var errorMessage: String?

    /// Parsed only when both fields are valid numbers, so the ratio label stays
    /// blank rather than flickering nonsense while typing.
    private var pendingPointSize: PointSize? {
        guard let width = Int(widthText), let height = Int(heightText),
              width > 0, height > 0
        else { return nil }
        return PointSize(widthInPoints: CGFloat(width), heightInPoints: CGFloat(height))
    }

    private var ratioDescription: String {
        pendingPointSize.flatMap(WindowGeometry.aspectRatioDescription(of:)) ?? "—"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("Width", text: $widthText)
                    .frame(width: 90)
                Text("×")
                TextField("Height", text: $heightText)
                    .frame(width: 90)
                Text("pixels")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Add", action: add)
                    .disabled(pendingPointSize == nil)
            }
            .textFieldStyle(.roundedBorder)

            HStack(spacing: 6) {
                Text("Aspect ratio")
                    .foregroundStyle(.secondary)
                Text(ratioDescription)
                    .monospacedDigit()
            }
            .font(.callout)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Divider()

            if model.customSizes.isEmpty {
                Text("No custom sizes yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                List {
                    ForEach(model.customSizes) { size in
                        HStack {
                            Text(size.resolution.label.map { "\(size.id) — \($0)" } ?? size.id)
                            Spacer()
                            Button("Remove") { model.removeCustomSize(size) }
                        }
                    }
                }
                .frame(height: 200)
            }
        }
        .scenePadding()
    }

    private func add() {
        guard let width = Int(widthText), let height = Int(heightText) else { return }
        do {
            try model.addCustomSize(widthInPoints: width, heightInPoints: height)
            widthText = ""
            heightText = ""
            errorMessage = nil
        } catch let error as CustomSizeError {
            errorMessage = error.description
        } catch {
            errorMessage = "\(error)"
        }
    }
}

private struct ShortcutsSettingsView: View {

    @EnvironmentObject private var model: MenuBarModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Each shortcut resizes to whatever is in that favorites position, "
                 + "so restarring keeps your shortcuts working.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // Deliberately NOT a Form/List. KeyboardShortcuts.Recorder is an
            // AppKit-hosted field, and Form's own key handling intercepts the
            // keystroke before the Recorder sees it: the field focuses but
            // never records anything. A plain VStack has no such interception.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(KeyboardShortcuts.Name.favoriteSlots.enumerated()), id: \.offset) {
                    slot, name in
                    // Every row must be structurally identical. A `if slot > 0`
                    // around this divider made rows 2-5 conditional content while
                    // row 1 was not, and the recorders in the conditional rows
                    // fell back to plain text-field behaviour: RecorderCocoa
                    // refuses to become first responder when its view is not
                    // properly in a window, and silently behaves like the
                    // NSSearchField it subclasses. Hide the divider by value,
                    // never by structure.
                    Divider()
                        .opacity(slot == 0 ? 0 : 1)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(FavoriteSlot.title(for: slot))
                            Text(assignment(for: slot))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        KeyboardShortcuts.Recorder(for: name)
                    }
                    .padding(.vertical, 8)
                }
            }
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.3)))

            // Below the favorites, not above them, and in the same container
            // shape. Placed first in the tab, this recorder ignored every
            // click and keystroke while the favorite recorders worked.
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open Quick Picker")
                        Text("Shows favorites and presets as numbered tiles")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    KeyboardShortcuts.Recorder(for: .quickPicker)
                }
                .padding(.vertical, 8)
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Disconnect or reconnect displays")
                        Text("Releases every external display, or brings them back")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    KeyboardShortcuts.Recorder(for: .toggleDisplays)
                }
                .padding(.vertical, 8)
            }
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.3)))
        }
        .scenePadding()
    }

    /// What this slot currently points at, so a shortcut is never a mystery.
    private func assignment(for slot: Int) -> String {
        let favorites = model.favoriteResolutionIDs
        guard favorites.indices.contains(slot) else { return "No favorite in this position" }
        return favorites[slot]
    }
}
