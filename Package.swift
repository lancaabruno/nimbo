// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nimbo",
    // Core Audio Process Taps (volume por app) exigem macOS 14.2+.
    platforms: [.macOS("14.2")],
    products: [.executable(name: "Nimbo", targets: ["Nimbo"])],
    targets: [
        .target(name: "NimboCore"),
        .target(
            name: "NimboMixer",
            dependencies: ["NimboCore"],
            // O motor de áudio roda em filas do Core Audio; segue o modo de linguagem do Swift 5.
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("AppKit"),
            ]
        ),
        .executableTarget(name: "Nimbo", dependencies: ["NimboCore", "NimboMixer"]),
        .testTarget(name: "NimboCoreTests", dependencies: ["NimboCore"]),
        .testTarget(
            name: "NimboMixerTests",
            dependencies: ["NimboMixer"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
