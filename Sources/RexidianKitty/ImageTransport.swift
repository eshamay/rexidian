import Foundation
import RexidianCShim

/// Moves raw RGBA pixels to the terminal the fastest way Rex supports.
///
/// Spike S5 measured both paths on Rex 1.0.1. Shared memory (`t=s`, raw RGBA)
/// is fastest. A PNG file (`t=f`) is the fallback, because Rex rejects raw
/// RGBA by file path with `EBADF: a file transmission must be a PNG (f=100)`.
public final class ImageTransport {
    public enum Method: Equatable, Sendable {
        case sharedMemory
        case pngFile
    }

    public private(set) var method: Method
    private let directory: URL
    private var counter = 0
    private let prefix: String

    /// - Parameters:
    ///   - method: The first method to try. A shared memory failure switches to `.pngFile` for good.
    ///   - directory: Where PNG files go. Each image id reuses one file name.
    public init(method: Method = .sharedMemory,
                directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("rexidian", isDirectory: true)) {
        self.method = method
        self.directory = directory
        // macOS limits shared memory names to 31 bytes, so keep this short.
        prefix = "/rxd\(getpid() % 100_000)-"
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Writes `rgba` (tightly packed, `width * height * 4` bytes) where the
    /// terminal can read it and returns the command that stores it as image `id`.
    public func prepare(id: UInt32, rgba: Data, width: Int, height: Int,
                        quiet: KittyQuiet = .errorsOnly) throws -> KittyCommand {
        precondition(rgba.count == width * height * 4, "RGBA buffer size doesn't match \(width)x\(height)")
        if method == .sharedMemory {
            counter += 1
            let name = "\(prefix)\(counter)"
            let err = rgba.withUnsafeBytes { buf in rx_shm_write(name, buf.baseAddress, buf.count) }
            if err == 0 {
                return Kitty.transmit(id: id, medium: .sharedMemoryRGBA(name: name, width: width, height: height),
                                      quiet: quiet)
            }
            method = .pngFile
        }
        let png = try Self.encodePNG(rgba: rgba, width: width, height: height)
        let url = directory.appendingPathComponent("tile-\(id).png")
        try png.write(to: url)
        return Kitty.transmit(id: id, medium: .pngFile(path: url.path), quiet: quiet)
    }

    /// Fast PNG (zlib level 1, no filtering).
    public static func encodePNG(rgba: Data, width: Int, height: Int, level: Int32 = 1) throws -> Data {
        var out: UnsafeMutablePointer<UInt8>?
        let len = rgba.withUnsafeBytes { buf in
            rx_png_encode(buf.bindMemory(to: UInt8.self).baseAddress, Int32(width), Int32(height), level, &out)
        }
        guard len > 0, let out else { throw TransportError.encodeFailed }
        return Data(bytesNoCopy: out, count: len, deallocator: .free)
    }

    public enum TransportError: Error {
        case encodeFailed
    }
}
