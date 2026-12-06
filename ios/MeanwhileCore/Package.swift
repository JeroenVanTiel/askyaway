// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "MeanwhileCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "MeanwhileCore", targets: ["MeanwhileCore"]),
    ],
    targets: [
        .target(name: "MeanwhileCore"),
        .testTarget(name: "MeanwhileCoreTests", dependencies: ["MeanwhileCore"]),
    ],
    swiftLanguageVersions: [.v5]
)
