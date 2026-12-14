import Foundation

/// The selected item and the scroll position of a list drawn in text rows,
/// for the outline and the picker.
public struct ListSelection: Equatable, Sendable {
    public private(set) var count: Int
    public private(set) var selected: Int
    /// Index of the first item shown.
    public private(set) var top = 0

    public init(count: Int, selected: Int = 0) {
        self.count = max(0, count)
        self.selected = count <= 0 ? 0 : min(max(0, selected), count - 1)
    }

    /// Changes the number of items, keeping the selection and scroll position in range.
    public mutating func update(count: Int) {
        self.count = max(0, count)
        selected = count <= 0 ? 0 : min(selected, count - 1)
        top = min(top, max(0, count - 1))
    }

    /// Moves the selection by `delta` and scrolls so it stays visible.
    public mutating func move(_ delta: Int, visible: Int) {
        guard count > 0 else { return }
        selected = min(max(0, selected + delta), count - 1)
        reveal(visible: visible)
    }

    public mutating func select(_ index: Int, visible: Int) {
        guard count > 0 else { return }
        selected = min(max(0, index), count - 1)
        reveal(visible: visible)
    }

    /// Scrolls just enough to show the selection, with `visible` rows of list.
    public mutating func reveal(visible: Int) {
        let visible = max(1, visible)
        if selected < top { top = selected }
        if selected >= top + visible { top = selected - visible + 1 }
        top = max(0, min(top, count - visible))
    }

    /// The item shown on list row `row` (0-based), if any.
    public func index(atListRow row: Int, visible: Int) -> Int? {
        let index = top + row
        guard row >= 0, row < visible, index < count else { return nil }
        return index
    }
}
