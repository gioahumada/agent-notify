// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "AgentNotifyKit",
    platforms: [.macOS(.v14)],
    products: [.library(name: "AgentNotifyKit", targets: ["AgentNotifyKit"])],
    targets: [
        .target(name: "AgentNotifyKit"),
        .testTarget(name: "AgentNotifyKitTests", dependencies: ["AgentNotifyKit"]),
    ]
)
