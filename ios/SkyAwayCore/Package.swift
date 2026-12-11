// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "SkyAwayCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SkyAwayCore", targets: ["SkyAwayCore"]),
    ],
    targets: [
        .target(name: "SkyAwayCore"),
        .testTarget(name: "SkyAwayCoreTests", dependencies: ["SkyAwayCore"]),
    ],
    swiftLanguageVersions: [.v5]
)
