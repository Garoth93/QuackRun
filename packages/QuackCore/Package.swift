// swift-tools-version: 5.9
// Logic package for the QuackRun app. Pure Swift (Foundation only):
// it must build and test on Linux with `swift test`.
import PackageDescription

let package = Package(
    name: "QuackCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "QuackCore", targets: ["QuackCore"])
    ],
    targets: [
        .target(name: "QuackCore", path: "Sources/QuackCore"),
        .testTarget(name: "QuackCoreTests", dependencies: ["QuackCore"], path: "Tests/QuackCoreTests")
    ]
)
