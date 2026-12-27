import CoreGraphics

/// One tile in the quick picker pop-up.
public struct QuickPickTile: Identifiable, Equatable {
    public let option: ResolutionOption
    /// The digit key that selects this tile, or nil once the digits run out.
    public let keyNumber: Int?
    public let isFavorite: Bool

    public var id: String { option.id }
}

/// Pure rules for the quick picker, kept free of AppKit so they are testable.
public enum QuickPicker {

    /// Digit keys 1 through 9 select tiles; 0 is left unused because it sits
    /// after 9 on the keyboard and would read as "tenth", not "zero".
    public static let numberedTileCount = 9

    /// Favorites first in star order — so their numbers match the favorite
    /// hotkeys — then the remaining visible presets. A preset that is also a
    /// favorite appears once, as a favorite.
    public static func tiles(
        favorites: [ResolutionOption],
        presets: [ResolutionOption]
    ) -> [QuickPickTile] {
        let favoriteIDs = Set(favorites.map(\.id))
        let ordered = favorites.map { ($0, true) }
            + presets.filter { !favoriteIDs.contains($0.id) }.map { ($0, false) }

        return ordered.enumerated().map { index, entry in
            QuickPickTile(
                option: entry.0,
                keyNumber: index < numberedTileCount ? index + 1 : nil,
                isFavorite: entry.1
            )
        }
    }

    /// The tile a digit key selects, if any.
    public static func tile(forKeyNumber number: Int, in tiles: [QuickPickTile]) -> QuickPickTile? {
        tiles.first { $0.keyNumber == number }
    }

    /// Origin that centres a panel of `panelSize` in a display's visible frame,
    /// in AppKit's bottom-left space, which is what NSWindow positions use.
    public static func centeredOrigin(
        for panelSize: PointSize,
        in visibleFrame: AppKitPointRect
    ) -> AppKitPointOrigin {
        AppKitPointOrigin(
            xInPoints: visibleFrame.origin.xInPoints
                + (visibleFrame.size.widthInPoints - panelSize.widthInPoints) / 2,
            yInPoints: visibleFrame.origin.yInPoints
                + (visibleFrame.size.heightInPoints - panelSize.heightInPoints) / 2
        )
    }
}
