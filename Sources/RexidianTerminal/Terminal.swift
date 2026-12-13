import Foundation

/// Size of the terminal in cells and pixels, from `TIOCGWINSZ`.
public struct TerminalSize: Equatable, Sendable {
    public var columns: Int
    public var rows: Int
    public var pixelWidth: Int
    public var pixelHeight: Int

    public init(columns: Int, rows: Int, pixelWidth: Int, pixelHeight: Int) {
        self.columns = columns
        self.rows = rows
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }

    /// Pixel size of one cell, or nil when the terminal doesn't report pixels.
    public var cellPixelSize: (width: Double, height: Double)? {
        guard columns > 0, rows > 0, pixelWidth > 0, pixelHeight > 0 else { return nil }
        return (Double(pixelWidth) / Double(columns), Double(pixelHeight) / Double(rows))
    }

    /// Reads the size of the terminal on `fd`, or nil when `fd` isn't a terminal.
    public static func current(fd: Int32 = STDOUT_FILENO) -> TerminalSize? {
        var ws = winsize()
        guard ioctl(fd, TIOCGWINSZ, &ws) == 0 else { return nil }
        return TerminalSize(columns: Int(ws.ws_col), rows: Int(ws.ws_row),
                            pixelWidth: Int(ws.ws_xpixel), pixelHeight: Int(ws.ws_ypixel))
    }
}

/// Escape sequences the viewer writes to report state to Rex.
public enum TerminalReport {
    /// OSC 2: set the tab / window title.
    public static func title(_ text: String) -> String {
        "\u{1B}]2;\(sanitize(text))\u{1B}\\"
    }

    /// OSC 52: put text on the clipboard of the client showing the pane.
    public static func clipboard(_ text: String) -> String {
        "\u{1B}]52;c;\(Data(text.utf8).base64EncodedString())\u{1B}\\"
    }

    /// OSC 11 query: ask for the default background color. The answer arrives
    /// on stdin as `ESC ] 11 ; rgb:RRRR/GGGG/BBBB ESC \` (or BEL-terminated).
    public static let backgroundQuery = "\u{1B}]11;?\u{1B}\\"

    /// OSC 7501 Program Status Protocol report. Rex shows it as the tab's
    /// spinner or badge. `message` is sent as base64, as the protocol requires.
    /// https://www.superlogical.com/rex/docs/build/program-status.md
    public static func status(_ state: ProgramState, app: String = "rexidian", message: String? = nil) -> String {
        var pairs = ["state=\(state.rawValue)", "app=\(app)"]
        if let message, !message.isEmpty {
            pairs.append("msg=" + Data(sanitize(message).utf8).base64EncodedString())
        }
        return "\u{1B}]7501;" + pairs.joined(separator: ":") + "\u{1B}\\"
    }

    public enum ProgramState: String, Sendable {
        case idle, working, done, blocked, error, clear
    }

    /// Strip control characters so a file name can't inject escape sequences.
    static func sanitize(_ text: String) -> String {
        String(text.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F }
            .map(Character.init))
    }
}

/// Parses an OSC 11 reply such as `rgb:1717/1b1b/1818` and tells whether the
/// background is dark, so the viewer can pick Obsidian's light or dark theme.
public enum BackgroundColor {
    public static func isDark(osc11Reply reply: String) -> Bool? {
        guard let range = reply.range(of: "rgb:") else { return nil }
        let parts = reply[range.upperBound...]
            .prefix { $0.isHexDigit || $0 == "/" }
            .split(separator: "/")
        guard parts.count == 3 else { return nil }
        let channels = parts.compactMap { part -> Double? in
            guard let value = UInt32(part, radix: 16), !part.isEmpty else { return nil }
            let max = Double((1 << (4 * part.count)) - 1)
            return Double(value) / max
        }
        guard channels.count == 3 else { return nil }
        // Relative luminance (sRGB coefficients, no gamma; good enough for light/dark).
        let luminance = 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
        return luminance < 0.5
    }
}
