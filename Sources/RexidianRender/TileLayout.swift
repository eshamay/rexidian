import Foundation

/// Splits a rendered page into tiles and works out which crops of which
/// tiles fill the pane at a scroll position.
///
/// Units: device pixels and terminal cell rows. Scrolling moves in whole rows
/// so every crop lines up with cell boundaries, and tiles are a whole number
/// of rows tall (at most `maxTilePixels`, because Rex rejects very tall images;
/// spike S3 found 8192 px OK and 16384 px rejected at 1600 px wide).
public struct TileLayout: Equatable, Sendable {
    public let cellHeight: Double
    public let columns: Int
    public let rows: Int
    public let pixelWidth: Int
    /// Document height in rows: the note (never less than the pane) plus
    /// `overscrollRows` of page background below it.
    public let documentRows: Int
    /// Rows the page may scroll past the end of the note. Rex for iPad
    /// covers the bottom of the pane with a docked keyboard and doesn't
    /// shrink the pane or say so (spike S8), so the end of a note has to be
    /// able to scroll up above it.
    public let overscrollRows: Int
    public let tileRows: Int

    /// Default cap on one tile's decoded size. A Rex terminal keeps about
    /// 128 MiB of kitty images and evicts the oldest first, even if it's on
    /// screen (spike S6), so tiles must stay small enough that the visible
    /// tiles of two layouts (old and new during a re-render) fit together.
    public static let defaultMaxTileBytes = 16 * 1024 * 1024

    public init(cellHeight: Double, columns: Int, rows: Int, pixelWidth: Int,
                documentPixelHeight: Double, overscrollRows: Int = 0, maxTilePixels: Int = 4096,
                maxTileBytes: Int = TileLayout.defaultMaxTileBytes) {
        precondition(cellHeight > 0 && rows > 0 && columns > 0)
        self.cellHeight = cellHeight
        self.columns = columns
        self.rows = rows
        self.pixelWidth = pixelWidth
        // A couple of pixels of slack so rounding doesn't add an empty row.
        let contentRows = Int(((documentPixelHeight - 2) / cellHeight).rounded(.up))
        self.overscrollRows = max(0, overscrollRows)
        documentRows = max(rows, contentRows) + self.overscrollRows
        tileRows = Self.tileRows(cellHeight: cellHeight, pixelWidth: pixelWidth,
                                 maxTilePixels: maxTilePixels, maxTileBytes: maxTileBytes)
    }

    /// Rows per tile: as many as fit under both the pixel-height cap and the byte cap.
    public static func tileRows(cellHeight: Double, pixelWidth: Int,
                                maxTilePixels: Int = 4096, maxTileBytes: Int = defaultMaxTileBytes) -> Int {
        let byBytes = maxTileBytes / max(1, pixelWidth * 4)
        let maxPixels = min(maxTilePixels, byBytes)
        return max(1, Int(Double(maxPixels) / cellHeight))
    }

    /// Decoded bytes of one full tile.
    public var tileBytes: Int { pixelWidth * pixelY(row: tileRows) * 4 }

    public var maxScrollRow: Int { max(0, documentRows - rows) }
    /// The scroll row that puts the end of the note at the bottom of the pane (for G and End).
    public var endScrollRow: Int { max(0, documentRows - overscrollRows - rows) }
    public var tileCount: Int { (documentRows + tileRows - 1) / tileRows }

    /// Pixel offset of the top of `row`.
    public func pixelY(row: Int) -> Int { Int((Double(row) * cellHeight).rounded()) }

    public struct Tile: Equatable, Sendable {
        public let index: Int
        public let firstRow: Int
        public let endRow: Int  // exclusive
        public let pixelTop: Int
        public let pixelHeight: Int
    }

    public func tile(_ index: Int) -> Tile {
        let first = index * tileRows
        let end = min(documentRows, first + tileRows)
        let top = pixelY(row: first)
        return Tile(index: index, firstRow: first, endRow: end, pixelTop: top, pixelHeight: pixelY(row: end) - top)
    }

    /// One placement: a crop of a tile shown at a pane row.
    public struct Piece: Equatable, Sendable {
        public let tile: Int
        public let cropY: Int
        public let cropHeight: Int
        /// 1-based pane row where the crop starts.
        public let paneRow: Int
        public let rowCount: Int
    }

    public func clampScroll(_ row: Int) -> Int { min(max(0, row), maxScrollRow) }

    /// The crops that fill the pane when the first visible document row is `scrollRow`.
    /// `paneRows` limits the crops to the top rows of the pane (the search bar takes the last one).
    public func pieces(scrollRow: Int, paneRows: Int? = nil) -> [Piece] {
        let top = clampScroll(scrollRow)
        let bottom = min(documentRows, top + min(rows, max(0, paneRows ?? rows)))
        var result: [Piece] = []
        var row = top
        while row < bottom {
            let t = tile(row / tileRows)
            let end = min(bottom, t.endRow)
            let cropY = pixelY(row: row) - t.pixelTop
            let cropH = pixelY(row: end) - pixelY(row: row)
            result.append(Piece(tile: t.index, cropY: cropY, cropHeight: cropH,
                                paneRow: row - top + 1, rowCount: end - row))
            row = end
        }
        return result
    }
}
