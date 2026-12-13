import Foundation

/// Finds the bundled web core (`index.html`, with `mermaid.js` beside it).
public enum WebCore {
    /// Order:
    /// 1. `REXIDIAN_WEB_DIR`
    /// 2. `../share/rexidian` next to the executable (installed layout, `make install`)
    /// 3. `web/dist` in a parent of the executable's directory (development layout:
    ///    the binary is in `<repo>/.build/<config>/`), so it works from any working directory
    /// 4. `web/dist` in the current directory
    public static func indexURL(environment: [String: String] = ProcessInfo.processInfo.environment,
                                executableURL: URL? = Bundle.main.executableURL,
                                currentDirectory: URL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
                                fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) })
        -> URL?
    {
        candidates(environment: environment, executableURL: executableURL, currentDirectory: currentDirectory)
            .first { fileExists($0.path) }
    }

    static func candidates(environment: [String: String], executableURL: URL?, currentDirectory: URL) -> [URL] {
        var result: [URL] = []
        if let dir = environment["REXIDIAN_WEB_DIR"] {
            result.append(URL(fileURLWithPath: dir).appendingPathComponent("index.html"))
        }
        if let exe = executableURL?.resolvingSymlinksInPath() {
            let bin = exe.deletingLastPathComponent()
            result.append(bin.appendingPathComponent("../share/rexidian/index.html").standardizedFileURL)
            var dir = bin
            for _ in 0..<5 {
                dir = dir.deletingLastPathComponent()
                result.append(dir.appendingPathComponent("web/dist/index.html"))
            }
        }
        result.append(currentDirectory.appendingPathComponent("web/dist/index.html"))
        return result
    }
}
