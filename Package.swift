// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "StudioMonitor",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "StudioMonitor", targets: ["StudioMonitor"]),
    ],
    targets: [
        // Lõi: logic thuần, chỉ dùng Foundation, test độc lập được.
        .target(name: "StudioCore", path: "Sources/StudioCore"),
        // App: data / service / ui / app.
        .executableTarget(
            name: "StudioMonitor",
            dependencies: ["StudioCore"],
            path: "Sources/StudioMonitor",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit"),
            ]
        ),
        .testTarget(
            name: "StudioCoreTests",
            dependencies: ["StudioCore"],
            path: "Tests/StudioCoreTests"
        ),
    ]
)
