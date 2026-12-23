// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DawnlineCore",
    platforms: [.iOS("26.0"), .macOS(.v14)],
    products: [.library(name: "DawnlineCore", targets: ["DawnlineCore"])],
    targets: [
        .target(name: "DawnlineCore", path: "Core"),
        .testTarget(name: "DawnlineCoreTests", dependencies: ["DawnlineCore"], path: "Tests/CoreTests")
    ]
)
