// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ConfigPad",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "ConfigPad", path: "Sources/ConfigPad")
    ]
)
