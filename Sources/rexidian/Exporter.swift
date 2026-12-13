import AppKit
import Foundation
import RexidianKitty
import RexidianRender

/// `rexidian FILE --export-png OUT.png`: renders the whole note to one PNG
/// without a terminal. Used for visual checks against Obsidian.
@MainActor
final class Exporter {
    private let file: URL
    private let output: URL
    private let cssWidth: Double
    private let scale: Double
    private let theme: String
    private let inlineTitle: Bool
    private let host: RenderHost
    private var settled = false

    init(file: URL, indexURL: URL, output: URL, cssWidth: Double, scale: Double, theme: String, inlineTitle: Bool) {
        self.file = file
        self.output = output
        self.cssWidth = cssWidth
        self.scale = scale
        self.theme = theme
        self.inlineTitle = inlineTitle
        host = RenderHost(indexURL: indexURL)
        host.onLayout = { [weak self] change in
            if case .settled = change { self?.settled = true }
        }
    }

    func start() {
        Task {
            do {
                try await host.load()
                let markdown = try String(contentsOf: file, encoding: .utf8)
                host.setViewport(width: cssWidth, height: 1000)
                _ = try await host.render(markdown: markdown, theme: theme,
                                          baseURL: file.deletingLastPathComponent(),
                                          inlineTitle: inlineTitle ? file.deletingPathExtension().lastPathComponent : nil)
                let deadline = Date().addingTimeInterval(5)
                while !settled && Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
                let height = try await host.documentHeight()
                // Export is a one-off, so a page-tall view is fine here (S2).
                host.setViewport(width: cssWidth, height: height)
                try await Task.sleep(nanoseconds: 50_000_000)
                let width = Int(cssWidth * scale), pixelHeight = Int((height * scale).rounded())
                let image = try await host.snapshot(cssY: 0, cssHeight: height, pixelWidth: width)
                // Fixed output size: the snapshot isn't always the requested size (see RGBA.pixels).
                let png = try ImageTransport.encodePNG(rgba: RGBA.pixels(of: image, width: width, height: pixelHeight),
                                                       width: width, height: pixelHeight, level: 6)
                try png.write(to: output)
                print("\(output.path): \(width)x\(pixelHeight) px\(settled ? "" : " (some resources were still loading)")")
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("rexidian: export failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}
