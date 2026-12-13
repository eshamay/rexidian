import AppKit
import Foundation
import WebKit

/// Hosts the web core in a WKWebView that is never put in a window, renders
/// notes through `window.rexidian`, and takes snapshots of parts of the page.
///
/// Spike S2: a WKWebView with no window renders and snapshots correctly, and
/// `WKSnapshotConfiguration.snapshotWidth` gives full-resolution pixels even
/// though the view's own backing scale is 1. The process needs an
/// NSApplication with activation policy `.prohibited` and a running main loop.
@MainActor
public final class RenderHost: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    public struct RenderResult: Sendable, Equatable {
        public var height: Double
        public var width: Double
        public var generation: Int
    }

    public enum Layout: Sendable, Equatable {
        /// The document height changed (CSS px).
        case resized(height: Double, generation: Int)
        /// Images, fonts, math, and diagrams finished loading.
        case settled(height: Double, generation: Int)
    }

    public enum HostError: Error, CustomStringConvertible {
        case loadFailed(String)
        case badResult(String)
        case snapshotFailed
        case javaScript(String)

        public var description: String {
            switch self {
            case let .loadFailed(s): "couldn't load the web core: \(s)"
            case let .badResult(s): "unexpected result from the web core: \(s)"
            case .snapshotFailed: "snapshot failed"
            case let .javaScript(s): "the web core threw: \(s)"
            }
        }
    }

    public let webView: WKWebView
    private let indexURL: URL
    private var loadContinuation: CheckedContinuation<Void, Error>?
    /// Called on the main actor when layout changes after a render.
    public var onLayout: ((Layout) -> Void)?

    public init(indexURL: URL) {
        self.indexURL = indexURL
        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        config.userContentController = controller
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
        super.init()
        controller.add(WeakMessageHandler(self), name: "rexidian")
        webView.navigationDelegate = self
    }

    /// Loads the web core. Read access covers the whole disk so a note's
    /// relative images load from wherever the note lives.
    public func load() async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            loadContinuation = cont
            webView.loadFileURL(indexURL, allowingReadAccessTo: URL(fileURLWithPath: "/"))
        }
    }

    /// Sets the page's layout viewport in CSS pixels. Snapshots can't be
    /// taller than `height`.
    public func setViewport(width: Double, height: Double) {
        webView.frame = NSRect(x: 0, y: 0, width: width, height: height)
    }

    public var viewportSize: CGSize { webView.frame.size }

    public func render(markdown: String, theme: String, baseURL: URL?, inlineTitle: String?,
                       notes: [String]? = nil) async throws -> RenderResult {
        var request: [String: Any] = ["theme": theme]
        if let baseURL { request["baseHref"] = baseURL.absoluteString }
        if let inlineTitle { request["inlineTitle"] = inlineTitle }
        if let notes { request["notes"] = notes }
        let args = try JSONSerialization.data(withJSONObject: [markdown, request])
        let argList = String(decoding: args, as: UTF8.self).dropFirst().dropLast()
        let js = "JSON.stringify(window.rexidian.render(\(argList)))"
        guard let json = try await evaluate(js) as? String,
              let obj = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let height = obj["height"] as? Double, let width = obj["width"] as? Double,
              let generation = obj["generation"] as? Int
        else { throw HostError.badResult("render") }
        return RenderResult(height: height, width: width, generation: generation)
    }

    /// Runs `js`. When the page throws, the error carries the JavaScript
    /// exception's message and line, not just "A JavaScript exception occurred".
    private func evaluate(_ js: String) async throws -> Any? {
        do {
            return try await webView.evaluateJavaScript(js)
        } catch let error as NSError {
            guard let message = error.userInfo["WKJavaScriptExceptionMessage"] as? String else { throw error }
            let line = (error.userInfo["WKJavaScriptExceptionLineNumber"] as? NSNumber).map { " (line \($0))" } ?? ""
            throw HostError.javaScript(message + line)
        }
    }

    /// Makes the page at least `css` pixels tall, so a snapshot band that ends
    /// past the content (rounded up to whole terminal rows) still has page
    /// background under it and the browser can scroll to it.
    public func setMinimumHeight(css: Double) async {
        _ = try? await webView.evaluateJavaScript(
            "document.documentElement.style.minHeight = '\(Int(css.rounded(.up)))px'; 1")
    }

    public struct ClickResult: Sendable, Equatable {
        /// "fold", "link", "other", or "none".
        public var target: String
        public var href: String?
        /// True for Obsidian internal links (wikilinks): `href` names a note.
        public var isInternal: Bool
    }

    /// Document y (CSS px) of the heading matching `fragment`, or nil.
    public func anchor(_ fragment: String) async -> Double? {
        let arg = String(decoding: (try? JSONSerialization.data(withJSONObject: [fragment])) ?? Data("[\"\"]".utf8),
                         as: UTF8.self).dropFirst().dropLast()
        guard let y = try? await webView.evaluateJavaScript("window.rexidian.anchor(\(arg))") as? Double, y >= 0
        else { return nil }
        return y
    }

    /// Clicks the page at document coordinates in CSS pixels.
    public func click(x: Double, y: Double) async throws -> ClickResult {
        guard let json = try await webView.evaluateJavaScript(
            "JSON.stringify(window.rexidian.click(\(x), \(y)))") as? String,
            let obj = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
            let target = obj["target"] as? String
        else { throw HostError.badResult("click") }
        return ClickResult(target: target, href: obj["href"] as? String, isInternal: obj["internal"] as? Bool ?? false)
    }

    /// Selects the text between two document points (CSS px) and returns it.
    /// The page paints the selection; take new snapshots to show it.
    public func select(fromX x0: Double, y y0: Double, toX x1: Double, y y1: Double) async throws -> String {
        guard let text = try await webView.evaluateJavaScript(
            "window.rexidian.select(\(x0), \(y0), \(x1), \(y1))") as? String
        else { throw HostError.badResult("select") }
        return text
    }

    public enum SelectionUnit: String, Sendable {
        /// Double click or tap.
        case word = "selectWord"
        /// Triple click or tap.
        case block = "selectBlock"
        /// Moves the nearer end of the current selection to the point.
        case extend = "extendSelection"
    }

    /// Selects by `unit` at a document point (CSS px) and returns the selected text.
    public func select(_ unit: SelectionUnit, x: Double, y: Double) async throws -> String {
        guard let text = try await webView.evaluateJavaScript("window.rexidian.\(unit.rawValue)(\(x), \(y))") as? String
        else { throw HostError.badResult(unit.rawValue) }
        return text
    }

    public struct Heading: Sendable, Equatable {
        public var level: Int
        public var text: String
        /// Document y in CSS px.
        public var y: Double
    }

    /// The note's visible headings in order.
    public func headings() async throws -> [Heading] {
        guard let json = try await webView.evaluateJavaScript("JSON.stringify(window.rexidian.headings())") as? String,
              let list = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]]
        else { throw HostError.badResult("headings") }
        return list.compactMap { h in
            guard let level = h["level"] as? Int, let text = h["text"] as? String, let y = h["y"] as? Double
            else { return nil }
            return Heading(level: level, text: text, y: y)
        }
    }

    public struct SearchResult: Sendable, Equatable {
        public var count: Int
        /// Index of the current match, or -1.
        public var active: Int
        /// Document y (CSS px) of the current match, or -1.
        public var y: Double
        public static let none = SearchResult(count: 0, active: -1, y: -1)
    }

    /// Highlights every match of `query` and makes current the first at or below document y `fromY` (CSS px).
    public func search(_ query: String, fromY: Double) async throws -> SearchResult {
        let arg = String(decoding: try JSONSerialization.data(withJSONObject: [query]), as: UTF8.self)
            .dropFirst().dropLast()
        return try await searchCall("window.rexidian.search(\(arg), \(fromY))")
    }

    /// Moves the current match by `delta`, wrapping around.
    public func searchStep(_ delta: Int) async throws -> SearchResult {
        try await searchCall("window.rexidian.searchStep(\(delta))")
    }

    public func clearSearch() async {
        _ = try? await webView.evaluateJavaScript("window.rexidian.clearSearch(); 1")
    }

    private func searchCall(_ js: String) async throws -> SearchResult {
        guard let json = try await webView.evaluateJavaScript("JSON.stringify(\(js))") as? String,
              let obj = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let count = obj["count"] as? Int, let active = obj["active"] as? Int, let y = obj["y"] as? Double
        else { throw HostError.badResult("search") }
        return SearchResult(count: count, active: active, y: y)
    }

    public func clearSelection() async {
        _ = try? await webView.evaluateJavaScript("window.rexidian.clearSelection(); 1")
    }

    public func documentHeight() async throws -> Double {
        guard let h = try await webView.evaluateJavaScript("window.rexidian.height()") as? Double else {
            throw HostError.badResult("height")
        }
        return h
    }

    /// Snapshots the page band `[cssY, cssY + cssHeight)` at `pixelWidth`
    /// pixels wide. `cssHeight` must not exceed the viewport height.
    ///
    /// The page scrolls so the band is visible, then the visible rect is
    /// captured. The browser clamps scrolling at the end of the document, so
    /// the rect is offset by however far the scroll fell short.
    public func snapshot(cssY: Double, cssHeight: Double, pixelWidth: Int) async throws -> CGImage {
        let width = webView.frame.width
        let scrolled = try await webView.evaluateJavaScript(
            "window.scrollTo(0, \(cssY)); window.scrollY") as? Double ?? 0
        let config = WKSnapshotConfiguration()
        config.rect = CGRect(x: 0, y: cssY - scrolled, width: width, height: cssHeight)
        config.snapshotWidth = NSNumber(value: pixelWidth)
        config.afterScreenUpdates = true
        let image = try await webView.takeSnapshot(configuration: config)
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw HostError.snapshotFailed
        }
        return cg
    }

    // MARK: WKNavigationDelegate

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadContinuation?.resume()
        loadContinuation = nil
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loadContinuation?.resume(throwing: HostError.loadFailed(error.localizedDescription))
        loadContinuation = nil
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                        withError error: Error) {
        loadContinuation?.resume(throwing: HostError.loadFailed(error.localizedDescription))
        loadContinuation = nil
    }

    // MARK: WKScriptMessageHandler

    public func userContentController(_ userContentController: WKUserContentController,
                                      didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String,
              let height = body["height"] as? Double, let generation = body["generation"] as? Int
        else { return }
        switch type {
        case "layout": onLayout?(.resized(height: height, generation: generation))
        case "settled": onLayout?(.settled(height: height, generation: generation))
        default: break
        }
    }
}

/// WKUserContentController retains its handlers; this breaks the cycle.
@MainActor
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: (any WKScriptMessageHandler)?
    init(_ target: any WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

/// Converts a snapshot to tightly packed 8-bit RGBA, the layout kitty `f=32` expects.
public enum RGBA {
    /// Draws `image` into a `width` x `height` RGBA buffer (by default, its own size).
    ///
    /// Pass the size you need: WKWebView doesn't always honor `snapshotWidth`
    /// in pixels. At a scale of 1.875 it returned a 2x image (3966 px for a
    /// 1983 px request) while 1.3125 came back exact, which put every crop of
    /// the iPad tiles in the wrong place. Drawing into a fixed size fixes it.
    public static func pixels(of image: CGImage, width: Int? = nil, height: Int? = nil) -> Data {
        let w = width ?? image.width, h = height ?? image.height
        var data = Data(count: w * h * 4)
        data.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                                          | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return data
    }
}
