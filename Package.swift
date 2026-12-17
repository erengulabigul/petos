// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "petos",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "petos", path: "Sources/petos")
    ]
)
