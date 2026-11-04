// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SimpleWindowArrange",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "SimpleWindowArrange", targets: ["SimpleWindowArrange"]),
        .library(name: "ZoneKit", targets: ["ZoneKit"]),
    ],
    targets: [
        // Lógica pura (modelo, geometria, presets, persistência). Sem AppKit, testável.
        .target(name: "ZoneKit"),
        // App de barra de menus: Accessibility API, atalhos, overlay e editor.
        .executableTarget(name: "SimpleWindowArrange", dependencies: ["ZoneKit"]),
        .testTarget(name: "ZoneKitTests", dependencies: ["ZoneKit"]),
    ]
)
