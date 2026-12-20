// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Taskovsky",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .executable(name: "Taskovsky", targets: ["Taskovsky"]),
        .library(name: "TaskovskySync", targets: ["TaskovskySync"]),
        .library(name: "TaskovskyDomain", targets: ["TaskovskyDomain"]),
        .library(name: "TaskovskyClipboard", targets: ["TaskovskyClipboard"]),
        .library(name: "TaskovskyWorkspace", targets: ["TaskovskyWorkspace"])
    ],
    targets: [
        .target(name: "TaskovskyDomain"),
        .target(name: "TaskovskyWorkspace", dependencies: ["TaskovskyDomain"]),
        .target(name: "TaskovskyClipboard", dependencies: ["TaskovskyDomain"]),
        .target(name: "MacProxyHTTP", linkerSettings: [.linkedLibrary("curl", .when(platforms: [.macOS]))]),
        .target(name: "TaskovskySync", dependencies: [
            "TaskovskyDomain", "TaskovskyWorkspace", .target(name: "MacProxyHTTP", condition: .when(platforms: [.macOS]))
        ], resources: [.copy("ListIcons")]),
        .target(name: "TaskovskyCore", dependencies: ["TaskovskyDomain", "TaskovskyWorkspace", "TaskovskySync"]),
        .executableTarget(name: "Taskovsky", dependencies: ["TaskovskyCore", "TaskovskyClipboard", "TaskovskySync"]),
        .testTarget(name: "TaskovskySyncTests", dependencies: ["TaskovskySync"], resources: [.copy("Fixtures")]),
        .testTarget(name: "TaskovskyMacTests", dependencies: ["Taskovsky"]),
        .testTarget(name: "TaskovskyCoreTests", dependencies: ["TaskovskyCore", "TaskovskyClipboard"]),
        .testTarget(name: "TaskovskyDomainTests", dependencies: ["TaskovskyDomain"]),
        .testTarget(name: "TaskovskyWorkspaceTests", dependencies: ["TaskovskyDomain", "TaskovskyWorkspace"])
    ],
    swiftLanguageModes: [.v5]
)
