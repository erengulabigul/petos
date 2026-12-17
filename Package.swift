// swift-tools-version:5.9
import PackageDescription

// Ortak çekirdek (Sources/petos/Core) her platformda derlenir; kabuk platforma göre seçilir:
// macOS'ta Mac/ (AppKit), Windows'ta Windows/ (Win32).
#if os(Windows)
let shellExclude = ["Mac"]
let testExclude = ["Mac"]
#else
let shellExclude = ["Windows"]
let testExclude: [String] = []
#endif

let package = Package(
    name: "petos",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "petos", path: "Sources/petos", exclude: shellExclude,
            linkerSettings: ["User32", "Gdi32", "Shell32", "Winmm", "Advapi32", "Dwmapi"].map {
                .linkedLibrary($0, .when(platforms: [.windows]))
            }),
        .testTarget(name: "petosTests", dependencies: ["petos"], path: "Tests/petosTests", exclude: testExclude),
    ]
)
