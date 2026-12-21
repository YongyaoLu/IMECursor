// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "IMECursor",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "IMECursor",
            path: "Sources/IMECursor"
        )
    ]
)
