// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SolidtimeMenuBar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "SolidtimeMenuBar",
            path: "Sources/SolidtimeMenuBar"
        )
    ]
)
