import Testing
@testable import RexidianRender

@Suite struct TileLayoutTests {
    // iPad pane from spike S4: 166x60 cells, 2656x1800 px, 16x30 px cells.
    let ipad = (cellHeight: 30.0, columns: 166, rows: 60, pixelWidth: 2656)

    func layout(docPx: Double) -> TileLayout {
        // Height cap only, to test the crop math on its own.
        TileLayout(cellHeight: ipad.cellHeight, columns: ipad.columns, rows: ipad.rows,
                   pixelWidth: ipad.pixelWidth, documentPixelHeight: docPx, maxTileBytes: .max)
    }

    @Test func byteCapKeepsTilesUnder16MiB() {
        // iPad pane seen in testing: 124x83 cells, 1984x2490 px (30 px rows).
        let ipadPane = TileLayout(cellHeight: 30, columns: 124, rows: 83, pixelWidth: 1984, documentPixelHeight: 8000)
        #expect(ipadPane.tileRows == 70)  // 16 MiB / (1984 * 4) = 2114 px -> 70 rows of 30 px
        #expect(ipadPane.tileBytes <= TileLayout.defaultMaxTileBytes)
        // Mac on the Retina display: 171x48 cells, 3762x2016 px (42 px rows).
        let retina = TileLayout(cellHeight: 42, columns: 171, rows: 48, pixelWidth: 3762, documentPixelHeight: 8000)
        #expect(retina.tileRows == 26)
        #expect(retina.tileBytes <= TileLayout.defaultMaxTileBytes)
        // Visible tiles of an old and a new layout fit together under Rex's 128 MiB (spike S6).
        for l in [ipadPane, retina] {
            let visibleTiles = (l.rows + l.tileRows - 1) / l.tileRows + 1
            #expect(2 * visibleTiles * l.tileBytes < 128 * 1024 * 1024)
        }
    }

    @Test func tilesAreWholeRowsUnderTheLimit() {
        let l = layout(docPx: 20_000)
        #expect(l.tileRows == 136)  // 136 * 30 = 4080 <= 4096
        #expect(l.tile(0).pixelHeight == 4080)
        #expect(l.documentRows == 667)
        #expect(l.tileCount == 5)
        let last = l.tile(4)
        #expect(last.firstRow == 544 && last.endRow == 667)
    }

    @Test func shortDocumentFillsThePane() {
        let l = layout(docPx: 300)
        #expect(l.documentRows == 60)
        #expect(l.maxScrollRow == 0)
        #expect(l.pieces(scrollRow: 5) == [.init(tile: 0, cropY: 0, cropHeight: 1800, paneRow: 1, rowCount: 60)])
    }

    @Test func overscrollLetsTheEndRiseAboveADockedKeyboard() {
        // Spike S8: the iPad keyboard covers the bottom of the pane and the pane keeps its size.
        let l = TileLayout(cellHeight: 30, columns: 59, rows: 83, pixelWidth: 944,
                           documentPixelHeight: 6000, overscrollRows: 41, maxTileBytes: .max)
        #expect(l.documentRows == 200 + 41)
        #expect(l.endScrollRow == 200 - 83)  // G: note's end at the pane's bottom
        #expect(l.maxScrollRow == 200 - 83 + 41)  // scrolling goes half a pane further
        #expect(l.clampScroll(1000) == l.maxScrollRow)
        // The extra rows are drawn from the page (its background), not left blank.
        let rowsShown = l.pieces(scrollRow: l.maxScrollRow).reduce(0) { $0 + $1.rowCount }
        #expect(rowsShown == 83)
    }

    @Test func paneRowsLeavesTheBottomRowFree() {
        let l = layout(docPx: 20_000)
        let pieces = l.pieces(scrollRow: 100, paneRows: l.rows - 1)
        #expect(pieces.reduce(0) { $0 + $1.rowCount } == l.rows - 1)
        #expect(pieces.last.map { $0.paneRow + $0.rowCount - 1 } == l.rows - 1)
    }

    @Test func shortNoteCanScrollByTheOverscroll() {
        let l = TileLayout(cellHeight: 30, columns: 59, rows: 83, pixelWidth: 944,
                           documentPixelHeight: 300, overscrollRows: 41, maxTileBytes: .max)
        #expect(l.endScrollRow == 0)
        #expect(l.maxScrollRow == 41)
    }

    @Test func viewportAcrossATileBoundary() {
        let l = layout(docPx: 20_000)
        let pieces = l.pieces(scrollRow: 100)
        #expect(pieces == [
            .init(tile: 0, cropY: 3000, cropHeight: 1080, paneRow: 1, rowCount: 36),
            .init(tile: 1, cropY: 0, cropHeight: 720, paneRow: 37, rowCount: 24),
        ])
        #expect(pieces.map(\.rowCount).reduce(0, +) == 60)
    }

    @Test func scrollClampsAtTheEnd() {
        let l = layout(docPx: 20_000)
        #expect(l.clampScroll(10_000) == 607)
        #expect(l.clampScroll(-5) == 0)
        // Rows 607..667 all sit in the last tile (544..667).
        #expect(l.pieces(scrollRow: 10_000) == [.init(tile: 4, cropY: 1890, cropHeight: 1800, paneRow: 1, rowCount: 60)])
    }

    @Test func fractionalCellHeightKeepsCropsContiguous() {
        let l = TileLayout(cellHeight: 21.5, columns: 171, rows: 46, pixelWidth: 1881, documentPixelHeight: 9000,
                           maxTileBytes: 4 * 1024 * 1024)  // small tiles: several boundaries in view
        for scroll in [0, 7, 150, l.maxScrollRow] {
            let pieces = l.pieces(scrollRow: scroll)
            #expect(pieces.map(\.rowCount).reduce(0, +) == 46)
            #expect(pieces.map(\.cropHeight).reduce(0, +) == l.pixelY(row: l.clampScroll(scroll) + 46) - l.pixelY(row: l.clampScroll(scroll)))
        }
    }

    @Test func roundingSlackDoesNotAddARow() {
        // Exactly 61 rows of content measured a pixel long must not become 62 rows.
        #expect(layout(docPx: 1831).documentRows == 61)
        #expect(layout(docPx: 1801).documentRows == 60)
        #expect(layout(docPx: 1833).documentRows == 62)
    }
}
