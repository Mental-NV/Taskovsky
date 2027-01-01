// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaskovskyVisualQA",
    platforms: [.macOS("14.4")],
    targets: [
        .executableTarget(name: "TaskovskyVisualQA"),
        .testTarget(name: "TaskovskyVisualQATests", dependencies: ["TaskovskyVisualQA"])
    ],
    swiftLanguageModes: [.v5]
)
