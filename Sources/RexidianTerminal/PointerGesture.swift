import Foundation

/// Turns left-button mouse events into clicks and drag selections.
///
/// A press followed by a release with little movement is a click, reported on
/// release at the press point, with a count: 2 for a double click, 3 for a
/// triple click. Rex for iPad sends a tap as a press and release together and
/// never reports finger drags (spike S7), so taps and their counts are how the
/// iPad selects text.
///
/// Movement past `threshold` pixels starts a drag. The drag's anchor is kept
/// in document pixels (pane y plus the scroll offset at the press), so
/// scrolling during the drag doesn't move it. The focus is reported in pane
/// pixels; the viewer maps it to the document when it applies the selection,
/// after any scrolling the drag caused.
///
/// All coordinates are device pixels, 0-based (the terminal's 1-based SGR
/// pixel positions minus one).
public struct PointerGesture: Sendable {
    public enum Action: Equatable, Sendable {
        case click(x: Int, y: Int, count: Int)
        /// The drag moved. `final` is true on release.
        case select(anchorX: Int, anchorDocY: Int, focusX: Int, focusY: Int, final: Bool)
    }

    /// Pixels the pointer must move before a press becomes a drag.
    public var threshold: Int
    /// A click this soon after the last one (seconds), and this close (pixels), adds to its count.
    public var multiClickInterval: TimeInterval
    public var multiClickDistance: Int
    private var press: (x: Int, y: Int, docY: Int)?
    private var dragging = false
    private var lastClick: (x: Int, docY: Int, time: TimeInterval, count: Int)?

    public init(threshold: Int = 6, multiClickInterval: TimeInterval = 0.5, multiClickDistance: Int = 40) {
        self.threshold = threshold
        self.multiClickInterval = multiClickInterval
        self.multiClickDistance = multiClickDistance
    }

    public var isDragging: Bool { dragging }

    /// Handles one event. `scrollPixels` is the document y at the top of the
    /// pane; `now` is in seconds. Returns nil for events that aren't left-button input.
    public mutating func handle(_ event: InputEvent, scrollPixels: Int,
                                now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Action? {
        switch event {
        case let .mouse(button, column, row, pressed) where button == 0:
            let x = max(0, column - 1), y = max(0, row - 1)
            if pressed {
                press = (x, y, y + scrollPixels)
                dragging = false
                return nil
            }
            defer { press = nil; dragging = false }
            // A release with no press (it was lost, or came before the viewer
            // started) does nothing: acting on it could follow a link nobody clicked.
            guard let start = press else { return nil }
            if dragging {
                lastClick = nil
                return .select(anchorX: start.x, anchorDocY: start.docY, focusX: x, focusY: y, final: true)
            }
            var count = 1
            if let last = lastClick, now - last.time <= multiClickInterval,
               abs(start.x - last.x) <= multiClickDistance, abs(start.docY - last.docY) <= multiClickDistance {
                count = last.count + 1
            }
            lastClick = (start.x, start.docY, now, count)
            return .click(x: start.x, y: start.y, count: count)
        case let .drag(button, column, row) where button == 0:
            guard let start = press else { return nil }
            let x = max(0, column - 1), y = max(0, row - 1)
            if !dragging {
                guard abs(x - start.x) > threshold || abs(y + scrollPixels - start.docY) > threshold else { return nil }
                dragging = true
            }
            return .select(anchorX: start.x, anchorDocY: start.docY, focusX: x, focusY: y, final: false)
        default:
            return nil
        }
    }
}
