import Foundation

/// A key the viewer understands.
public enum Key: Equatable, Sendable {
    case character(Character)
    /// A control chord such as Ctrl-C, given as the lowercase letter.
    case control(Character)
    case up, down, left, right
    case pageUp, pageDown, home, end
    case enter, tab, backspace, escape
}

/// One thing that arrived on stdin. Terminal replies and typed keys share the
/// stream, and Rex delivers key repeat in batches (spike S3), so one read can
/// hold several of these.
public enum InputEvent: Equatable, Sendable {
    case key(Key)
    /// Mouse wheel; positive `lines` scrolls down.
    case wheel(lines: Int, column: Int, row: Int)
    /// SGR mouse button press or release (1-based cell coordinates).
    case mouse(button: Int, column: Int, row: Int, pressed: Bool)
    /// Mouse moved with a button held (mode 1002). `button` has the motion
    /// bit (32) removed, so a left-button drag reports 0 like its press.
    case drag(button: Int, column: Int, row: Int)
    /// Body of a kitty graphics reply, between `ESC _G` and `ESC \`.
    case kittyReply(String)
    /// OSC 11 reply, such as `rgb:1717/1b1b/1818`.
    case backgroundColor(String)
    /// A paste in bracketed paste mode.
    case paste(String)
}

/// Turns raw stdin bytes into `InputEvent`s. Keeps an incomplete escape
/// sequence until the next `feed`.
public struct InputDecoder: Sendable {
    private var buffer: [UInt8] = []
    private var pasting: [UInt8]?

    public init() {}

    /// True when a lone ESC is waiting; call `flush()` after a short pause to
    /// report it as the Escape key.
    public var hasPendingEscape: Bool { buffer == [0x1B] }

    public mutating func flush() -> [InputEvent] {
        defer { buffer.removeAll() }
        return buffer == [0x1B] ? [.key(.escape)] : []
    }

    public mutating func feed(_ bytes: [UInt8]) -> [InputEvent] {
        buffer += bytes
        var events: [InputEvent] = []
        var i = 0
        let b = buffer
        scan: while i < b.count {
            if var paste = pasting {
                // Bracketed paste ends with ESC [ 2 0 1 ~
                if let end = Self.find([0x1B, 0x5B, 0x32, 0x30, 0x31, 0x7E], in: b, from: i) {
                    paste += b[i..<end]
                    events.append(.paste(String(decoding: paste, as: UTF8.self)))
                    pasting = nil
                    i = end + 6
                    continue
                }
                paste += b[i...]
                pasting = paste
                i = b.count
                break
            }
            let c = b[i]
            if c == 0x1B {
                guard i + 1 < b.count else { break scan }  // lone ESC so far: wait
                switch b[i + 1] {
                case 0x5F:  // ESC _ ... ESC \   (APC: kitty graphics reply)
                    guard let end = Self.find([0x1B, 0x5C], in: b, from: i + 2) else { break scan }
                    let body = b[(i + 2)..<end]
                    if body.first == 0x47 {  // "G"
                        events.append(.kittyReply(String(decoding: body.dropFirst(), as: UTF8.self)))
                    }
                    i = end + 2
                case 0x5D:  // ESC ] ... (ST or BEL)   (OSC reply)
                    guard let (end, termLen) = Self.findST(in: b, from: i + 2) else { break scan }
                    let body = String(decoding: b[(i + 2)..<end], as: UTF8.self)
                    if body.hasPrefix("11;") {
                        events.append(.backgroundColor(String(body.dropFirst(3))))
                    }
                    i = end + termLen
                case 0x5B:  // CSI
                    var j = i + 2
                    while j < b.count, !(0x40...0x7E).contains(b[j]) { j += 1 }
                    guard j < b.count else { break scan }
                    let params = String(decoding: b[(i + 2)..<j], as: UTF8.self)
                    if params == "200" && b[j] == 0x7E {
                        pasting = []
                    } else if let event = Self.csi(params: params, final: b[j]) {
                        events.append(event)
                    }
                    i = j + 1
                case 0x4F:  // SS3: ESC O x
                    guard i + 2 < b.count else { break scan }
                    if let key = Self.ss3(b[i + 2]) { events.append(.key(key)) }
                    i += 3
                default:  // Alt + key: report the key alone
                    i += 1
                }
                continue
            }
            switch c {
            case 0x0D, 0x0A: events.append(.key(.enter)); i += 1
            case 0x09: events.append(.key(.tab)); i += 1
            case 0x7F, 0x08: events.append(.key(.backspace)); i += 1
            case 0x01...0x1A:
                events.append(.key(.control(Character(UnicodeScalar(c + 0x60)))))
                i += 1
            case 0x20...0x7E:
                events.append(.key(.character(Character(UnicodeScalar(c)))))
                i += 1
            case 0xC0...0xFF:  // UTF-8 lead byte
                let len = c >= 0xF0 ? 4 : c >= 0xE0 ? 3 : 2
                guard i + len <= b.count else { break scan }
                let s = String(decoding: b[i..<(i + len)], as: UTF8.self)
                if let ch = s.first { events.append(.key(.character(ch))) }
                i += len
            default:
                i += 1
            }
        }
        buffer = Array(b[min(i, b.count)...])
        return events
    }

    static func csi(params: String, final: UInt8) -> InputEvent? {
        switch final {
        case 0x41: return .key(.up)
        case 0x42: return .key(.down)
        case 0x43: return .key(.right)
        case 0x44: return .key(.left)
        case 0x48: return .key(.home)
        case 0x46: return .key(.end)
        case 0x7E:
            switch params {
            case "1", "7": return .key(.home)
            case "4", "8": return .key(.end)
            case "5": return .key(.pageUp)
            case "6": return .key(.pageDown)
            default: return nil
            }
        case 0x4D, 0x6D:  // SGR mouse: ESC [ < b ; x ; y M (press) / m (release)
            guard params.hasPrefix("<") else { return nil }
            let parts = params.dropFirst().split(separator: ";").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            let (button, column, row) = (parts[0], parts[1], parts[2])
            if button & 64 != 0 {
                // Wheel: low two bits give the direction, 0 up, 1 down, 2 left,
                // 3 right. Bits 4/8/16 are Shift/Alt/Ctrl. A trackpad sends
                // sideways events while scrolling; they must not count as up/down.
                switch button & 3 {
                case 0: return .wheel(lines: -1, column: column, row: row)
                case 1: return .wheel(lines: 1, column: column, row: row)
                default: return nil
                }
            }
            if button & 32 != 0 {
                // Motion. Low bits 3 mean no button is held (mode 1003 only).
                guard button & 3 != 3 else { return nil }
                return .drag(button: button & ~32, column: column, row: row)
            }
            return .mouse(button: button, column: column, row: row, pressed: final == 0x4D)
        default:
            return nil
        }
    }

    static func ss3(_ c: UInt8) -> Key? {
        switch c {
        case 0x41: return .up
        case 0x42: return .down
        case 0x43: return .right
        case 0x44: return .left
        case 0x48: return .home
        case 0x46: return .end
        default: return nil
        }
    }

    static func find(_ needle: [UInt8], in hay: [UInt8], from start: Int) -> Int? {
        guard needle.count <= hay.count, start <= hay.count - needle.count else { return nil }
        var i = start
        while i <= hay.count - needle.count {
            if hay[i] == needle[0] && Array(hay[i..<(i + needle.count)]) == needle { return i }
            i += 1
        }
        return nil
    }

    /// Finds an OSC terminator: BEL, or ESC \. Returns its index and length.
    static func findST(in b: [UInt8], from start: Int) -> (Int, Int)? {
        var i = start
        while i < b.count {
            if b[i] == 0x07 { return (i, 1) }
            if b[i] == 0x1B, i + 1 < b.count, b[i + 1] == 0x5C { return (i, 2) }
            i += 1
        }
        return nil
    }
}
