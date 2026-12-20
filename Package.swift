// swift-tools-version:5.9
// Gói Swift chỉ dùng cho lõi (StudioCore) và unit test: `swift test`.
// App và widget build bằng Xcode từ project.yml (XcodeGen) — xem scripts/build_app.sh.
import PackageDescription

let package = Package(
    name: "StudioMonitor",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "StudioCore", targets: ["StudioCore"]),
    ],
    targets: [
        .target(name: "StudioCore", path: "Sources/StudioCore"),
        .testTarget(name: "StudioCoreTests", dependencies: ["StudioCore"], path: "Tests/StudioCoreTests"),
    ]
)
