// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LeafImage",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "LeafImage", targets: ["LeafImage"])],
    targets: [
        .target(name: "LeafImageCore"),
        .executableTarget(name: "LeafImage", dependencies: ["LeafImageCore"]),
        .testTarget(name: "LeafImageCoreTests", dependencies: ["LeafImageCore"]),
        .testTarget(name: "LeafImageTests", dependencies: ["LeafImage"])
    ],
    swiftLanguageModes: [.v5]
)
