import Foundation
import Testing
@testable import RexidianRender

@Suite struct WebCoreTests {
    @Test func devBuildFindsRepoWebDistFromAnyDirectory() {
        let exe = URL(fileURLWithPath: "/repo/.build/arm64-apple-macosx/debug/rexidian")
        let found = WebCore.indexURL(environment: [:], executableURL: exe,
                                     currentDirectory: URL(fileURLWithPath: "/tmp/elsewhere"),
                                     fileExists: { $0 == "/repo/web/dist/index.html" })
        #expect(found?.path == "/repo/web/dist/index.html")
    }

    @Test func installedLayoutWins() {
        let exe = URL(fileURLWithPath: "/home/u/.local/bin/rexidian")
        let found = WebCore.indexURL(environment: [:], executableURL: exe,
                                     currentDirectory: URL(fileURLWithPath: "/repo"),
                                     fileExists: { $0 == "/home/u/.local/share/rexidian/index.html" || $0 == "/repo/web/dist/index.html" })
        #expect(found?.path == "/home/u/.local/share/rexidian/index.html")
    }

    @Test func environmentOverride() {
        let found = WebCore.indexURL(environment: ["REXIDIAN_WEB_DIR": "/opt/web"], executableURL: nil,
                                     currentDirectory: URL(fileURLWithPath: "/"),
                                     fileExists: { _ in true })
        #expect(found?.path == "/opt/web/index.html")
    }
}
