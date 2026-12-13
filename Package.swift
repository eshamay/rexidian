// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Rexidian",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "rexidian", targets: ["rexidian"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        // C helpers: shm_open (variadic, so Swift can't call it) and a zlib PNG encoder.
        .target(name: "RexidianCShim", linkerSettings: [.linkedLibrary("z")]),
        // Raw mode, window and pixel size, input decoding, OSC queries and reports.
        .target(name: "RexidianTerminal"),
        // Kitty graphics protocol: commands, replies, and the shared memory / PNG transport.
        .target(name: "RexidianKitty", dependencies: ["RexidianCShim"]),
        // Offscreen WKWebView host for the web core, JS bridge, snapshots.
        .target(name: "RexidianRender"),
        .executableTarget(
            name: "rexidian",
            dependencies: [
                "RexidianTerminal",
                "RexidianKitty",
                "RexidianRender",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(name: "RexidianKittyTests", dependencies: ["RexidianKitty"]),
        .testTarget(name: "RexidianTerminalTests", dependencies: ["RexidianTerminal"]),
        .testTarget(name: "RexidianRenderTests", dependencies: ["RexidianRender"]),
    ]
)
