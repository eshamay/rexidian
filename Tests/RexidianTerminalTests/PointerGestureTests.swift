import Testing
@testable import RexidianTerminal

@Suite struct PointerGestureTests {
    private func press(_ x: Int, _ y: Int) -> InputEvent { .mouse(button: 0, column: x + 1, row: y + 1, pressed: true) }
    private func release(_ x: Int, _ y: Int) -> InputEvent { .mouse(button: 0, column: x + 1, row: y + 1, pressed: false) }
    private func drag(_ x: Int, _ y: Int) -> InputEvent { .drag(button: 0, column: x + 1, row: y + 1) }

    @Test func pressAndReleaseIsAClickAtThePressPoint() {
        var g = PointerGesture(threshold: 6)
        #expect(g.handle(press(100, 50), scrollPixels: 0) == nil)
        #expect(g.handle(drag(103, 52), scrollPixels: 0) == nil)  // jitter under the threshold
        #expect(g.handle(release(104, 52), scrollPixels: 0) == .click(x: 100, y: 50, count: 1))
        #expect(!g.isDragging)
    }

    @Test func movementPastThresholdStartsADrag() {
        var g = PointerGesture(threshold: 6)
        _ = g.handle(press(100, 50), scrollPixels: 1000)
        #expect(g.handle(drag(120, 50), scrollPixels: 1000)
            == .select(anchorX: 100, anchorDocY: 1050, focusX: 120, focusY: 50, final: false))
        #expect(g.isDragging)
        // Once dragging, small moves still report.
        #expect(g.handle(drag(121, 51), scrollPixels: 1000)
            == .select(anchorX: 100, anchorDocY: 1050, focusX: 121, focusY: 51, final: false))
        #expect(g.handle(release(130, 60), scrollPixels: 1000)
            == .select(anchorX: 100, anchorDocY: 1050, focusX: 130, focusY: 60, final: true))
        #expect(!g.isDragging)
    }

    @Test func anchorStaysInDocumentWhenTheDragScrolls() {
        var g = PointerGesture(threshold: 6)
        _ = g.handle(press(10, 300), scrollPixels: 0)
        // The pane scrolled 400 px while the pointer sat still: that's movement in the document.
        #expect(g.handle(drag(10, 300), scrollPixels: 400)
            == .select(anchorX: 10, anchorDocY: 300, focusX: 10, focusY: 300, final: false))
    }

    @Test func otherButtonsAndStrayEventsAreIgnored() {
        var g = PointerGesture()
        #expect(g.handle(.mouse(button: 2, column: 5, row: 5, pressed: true), scrollPixels: 0) == nil)
        #expect(g.handle(.drag(button: 2, column: 50, row: 50), scrollPixels: 0) == nil)
        #expect(g.handle(drag(50, 50), scrollPixels: 0) == nil)  // drag with no press
        #expect(g.handle(.key(.character("j")), scrollPixels: 0) == nil)
    }

    /// A tap as Rex for iPad sends it (spike S7): press and release in the same millisecond.
    private func tap(_ g: inout PointerGesture, _ x: Int, _ y: Int, at t: Double, scroll: Int = 0) -> PointerGesture.Action? {
        _ = g.handle(press(x, y), scrollPixels: scroll, now: t)
        return g.handle(release(x, y), scrollPixels: scroll, now: t + 0.001)
    }

    @Test func doubleAndTripleTapsCount() {
        var g = PointerGesture()
        // Spike S7: a double tap came 120 ms apart and 12 px off.
        #expect(tap(&g, 283, 156, at: 10.0) == .click(x: 283, y: 156, count: 1))
        #expect(tap(&g, 287, 144, at: 10.12) == .click(x: 287, y: 144, count: 2))
        #expect(tap(&g, 285, 150, at: 10.3) == .click(x: 285, y: 150, count: 3))
    }

    @Test func slowOrDistantTapsStartOver() {
        var g = PointerGesture(multiClickInterval: 0.5, multiClickDistance: 40)
        _ = tap(&g, 100, 100, at: 1.0)
        #expect(tap(&g, 100, 100, at: 1.7) == .click(x: 100, y: 100, count: 1))  // too slow
        #expect(tap(&g, 300, 100, at: 1.8) == .click(x: 300, y: 100, count: 1))  // too far
    }

    @Test func multiClickDistanceIsInTheDocument() {
        // Same pane point, but the page scrolled a long way between taps: not a double tap.
        var g = PointerGesture()
        _ = tap(&g, 100, 100, at: 1.0, scroll: 0)
        #expect(tap(&g, 100, 100, at: 1.1, scroll: 500) == .click(x: 100, y: 100, count: 1))
    }

    @Test func aDragResetsTheCount() {
        var g = PointerGesture()
        _ = tap(&g, 100, 100, at: 1.0)
        _ = g.handle(press(100, 100), scrollPixels: 0, now: 1.1)
        _ = g.handle(drag(200, 100), scrollPixels: 0, now: 1.15)
        _ = g.handle(release(200, 100), scrollPixels: 0, now: 1.2)
        #expect(tap(&g, 100, 100, at: 1.3) == .click(x: 100, y: 100, count: 1))
    }

    @Test func releaseWithoutPressDoesNothing() {
        // Acting on a stray release could follow a link nobody clicked.
        var g = PointerGesture()
        #expect(g.handle(release(7, 8), scrollPixels: 0) == nil)
    }
}
