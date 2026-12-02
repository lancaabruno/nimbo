// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nimbo",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Nimbo", targets: ["Nimbo"])],
    targets: [
        .target(name: "NimboCore"),
        .executableTarget(name: "Nimbo", dependencies: ["NimboCore"]),
        .testTarget(name: "NimboCoreTests", dependencies: ["NimboCore"]),
    ]
)
