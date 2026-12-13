import Foundation

/// One kitty graphics protocol command: `ESC _G <control keys> ; <payload> ESC \`.
///
/// Reference: https://sw.kovidgoyal.net/kitty/graphics-protocol/
/// Keys keep the protocol's one-letter names so the encoded bytes are easy to
/// compare against the spec and against captures from a real terminal.
public struct KittyCommand: Equatable, Sendable {
    /// Control keys in the order they are written. Order doesn't matter to the
    /// terminal, but a stable order keeps tests and captures readable.
    public var keys: [(String, String)]
    /// Payload, already base64-encoded (a base64 file path or shared memory name).
    public var payload: String?

    public init(keys: [(String, String)], payload: String? = nil) {
        self.keys = keys
        self.payload = payload
    }

    public static func == (lhs: KittyCommand, rhs: KittyCommand) -> Bool {
        lhs.payload == rhs.payload
            && lhs.keys.count == rhs.keys.count
            && zip(lhs.keys, rhs.keys).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
    }

    /// The escape sequence to write to the terminal.
    public var encoded: String {
        let control = keys.map { "\($0.0)=\($0.1)" }.joined(separator: ",")
        if let payload {
            return "\u{1B}_G\(control);\(payload)\u{1B}\\"
        }
        return "\u{1B}_G\(control)\u{1B}\\"
    }
}

/// How the terminal should answer a command (`q=`).
public enum KittyQuiet: Int, Sendable {
    /// Answer OK and errors.
    case all = 0
    /// Answer errors only. Placements use this so a lost image shows up as ENOENT.
    case errorsOnly = 1
    /// Never answer.
    case none = 2
}

/// Where the terminal reads image data from.
public enum KittyMedium: Equatable, Sendable {
    /// A PNG file on the terminal's machine (`t=f`). Rex accepts only PNG this way.
    case pngFile(path: String)
    /// Raw 8-bit RGBA in a POSIX shared memory object (`t=s`). The terminal unlinks it after reading.
    case sharedMemoryRGBA(name: String, width: Int, height: Int)
}

public enum Kitty {
    /// Ask whether the terminal supports kitty graphics. A supporting terminal
    /// answers `ESC _G i=<id>;OK ESC \`.
    public static func query(id: UInt32) -> KittyCommand {
        KittyCommand(keys: [("i", "\(id)"), ("s", "1"), ("v", "1"), ("a", "q"), ("t", "d"), ("f", "24")],
                     payload: "AAAA")
    }

    /// Transmit a PNG by file path (`t=f`) and store it under `id` without
    /// displaying it. The terminal reads the file itself, so no image bytes go
    /// through the pty. Quiet mode 2 suppresses the OK reply.
    public static func transmitPNGFile(id: UInt32, path: String) -> KittyCommand {
        KittyCommand(keys: [("a", "t"), ("f", "100"), ("t", "f"), ("i", "\(id)"), ("q", "2")],
                     payload: Data(path.utf8).base64EncodedString())
    }

    /// Store image `id` from `medium` without displaying it (`a=t`).
    public static func transmit(id: UInt32, medium: KittyMedium, quiet: KittyQuiet = .errorsOnly) -> KittyCommand {
        switch medium {
        case let .pngFile(path):
            return KittyCommand(keys: [("a", "t"), ("f", "100"), ("t", "f"), ("i", "\(id)"), ("q", "\(quiet.rawValue)")],
                                payload: Data(path.utf8).base64EncodedString())
        case let .sharedMemoryRGBA(name, width, height):
            return KittyCommand(keys: [("a", "t"), ("f", "32"), ("s", "\(width)"), ("v", "\(height)"),
                                       ("t", "s"), ("S", "\(width * height * 4)"), ("i", "\(id)"),
                                       ("q", "\(quiet.rawValue)")],
                                payload: Data(name.utf8).base64EncodedString())
        }
    }

    /// Show a source rectangle of stored image `id` at the cursor, scaled to
    /// `columns` x `rows` cells. Re-placing with the same placement id replaces
    /// the previous placement, which is how the viewer scrolls without
    /// re-transmitting the image. `C=1` keeps the cursor where it is.
    public static func place(id: UInt32, placement: UInt32,
                             x: Int, y: Int, width: Int, height: Int,
                             columns: Int, rows: Int,
                             z: Int = 0, quiet: KittyQuiet = .none) -> KittyCommand {
        var keys: [(String, String)] = [("a", "p"), ("i", "\(id)"), ("p", "\(placement)"),
                                        ("x", "\(x)"), ("y", "\(y)"), ("w", "\(width)"), ("h", "\(height)"),
                                        ("c", "\(columns)"), ("r", "\(rows)"), ("C", "1")]
        if z != 0 { keys.append(("z", "\(z)")) }
        keys.append(("q", "\(quiet.rawValue)"))
        return KittyCommand(keys: keys)
    }

    /// Remove every placement of image `id` but keep its data (`d=i`), so it
    /// can be placed again without a new transmit.
    public static func deletePlacements(id: UInt32) -> KittyCommand {
        KittyCommand(keys: [("a", "d"), ("d", "i"), ("i", "\(id)"), ("q", "2")])
    }

    /// Delete image `id` and free its stored data (`d=I`).
    public static func delete(id: UInt32) -> KittyCommand {
        KittyCommand(keys: [("a", "d"), ("d", "I"), ("i", "\(id)"), ("q", "2")])
    }

    /// Delete every image and free its data (`d=A`).
    public static func deleteAll() -> KittyCommand {
        KittyCommand(keys: [("a", "d"), ("d", "A"), ("q", "2")])
    }
}

/// A terminal's answer to a kitty graphics command, such as `i=7,p=1;OK` or
/// `i=7,p=1;ENOENT: image not found`.
public struct KittyReply: Equatable, Sendable {
    public var imageID: UInt32?
    public var placementID: UInt32?
    /// `OK`, or the error text, such as `ENOENT: image not found`.
    public var message: String

    public var isOK: Bool { message == "OK" }
    /// The error code before the colon, such as `ENOENT`, or nil for OK.
    public var errorCode: String? {
        isOK ? nil : String(message.prefix { $0 != ":" })
    }

    /// Parses the body between `ESC _G` and `ESC \`.
    public init?(body: String) {
        guard let semi = body.firstIndex(of: ";") else { return nil }
        let control = body[..<semi]
        message = String(body[body.index(after: semi)...])
        for pair in control.split(separator: ",") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            guard kv.count == 2 else { continue }
            switch kv[0] {
            case "i": imageID = UInt32(kv[1])
            case "p": placementID = UInt32(kv[1])
            default: break
            }
        }
    }
}

/// Synchronized output (DEC mode 2026): the terminal holds drawing between
/// begin and end, so a crop change appears in one frame.
public enum SyncOutput {
    public static let begin = "\u{1B}[?2026h"
    public static let end = "\u{1B}[?2026l"
}
