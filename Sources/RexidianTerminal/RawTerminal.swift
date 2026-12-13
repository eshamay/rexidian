import Foundation

/// Puts the terminal on stdin into raw mode and restores it later.
public final class RawTerminal: @unchecked Sendable {
    private var saved = termios()
    private var active = false
    private let lock = NSLock()

    public init() {}

    /// True when stdin and stdout are both terminals.
    public static var isInteractive: Bool { isatty(STDIN_FILENO) == 1 && isatty(STDOUT_FILENO) == 1 }

    public func enter() {
        lock.lock(); defer { lock.unlock() }
        guard !active, tcgetattr(STDIN_FILENO, &saved) == 0 else { return }
        var raw = saved
        cfmakeraw(&raw)
        tcsetattr(STDIN_FILENO, TCSANOW, &raw)
        active = true
    }

    public func restore() {
        lock.lock(); defer { lock.unlock() }
        guard active else { return }
        tcsetattr(STDIN_FILENO, TCSANOW, &saved)
        active = false
    }
}

/// Writes all of `string` to stdout, retrying short writes.
public func writeOut(_ string: String) {
    var bytes = Array(string.utf8)
    var offset = 0
    while offset < bytes.count {
        let n = bytes.withUnsafeMutableBytes { buf in
            Darwin.write(STDOUT_FILENO, buf.baseAddress! + offset, buf.count - offset)
        }
        if n > 0 {
            offset += n
        } else if n < 0 && errno == EINTR {
            continue
        } else {
            break
        }
    }
}

/// Fixed control sequences.
public enum Control {
    public static let alternateScreenOn = "\u{1B}[?1049h"
    public static let alternateScreenOff = "\u{1B}[?1049l"
    public static let cursorHide = "\u{1B}[?25l"
    public static let cursorShow = "\u{1B}[?25h"
    /// Mouse tracking in SGR format with pixel coordinates (1016), so clicks
    /// land on exact page positions and the wheel arrives as events. 1002 adds
    /// motion reports while a button is held, for drag selection. Mouse events
    /// then carry pixels, not cells, in `column`/`row`.
    public static let mouseOn = "\u{1B}[?1000h\u{1B}[?1002h\u{1B}[?1006h\u{1B}[?1016h"
    public static let mouseOff = "\u{1B}[?1016l\u{1B}[?1006l\u{1B}[?1002l\u{1B}[?1000l"
    public static let bracketedPasteOn = "\u{1B}[?2004h"
    public static let bracketedPasteOff = "\u{1B}[?2004l"

    /// Move the cursor to a 1-based row and column.
    public static func moveTo(row: Int, column: Int = 1) -> String { "\u{1B}[\(row);\(column)H" }
    /// Erase the whole line the cursor is on. Unlike ED 2, this keeps stored kitty images (spike S3).
    public static let eraseLine = "\u{1B}[2K"

    /// Erase rows 1...rows one line at a time. Never use ED 2 (`ESC [2J`) while
    /// kitty images are stored: Rex deletes their data and placements then get ENOENT.
    public static func eraseRows(_ rows: Int) -> String {
        (1...max(rows, 1)).map { moveTo(row: $0) + eraseLine }.joined()
    }
}
