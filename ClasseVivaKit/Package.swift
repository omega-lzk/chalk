// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ClasseVivaKit",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "ClasseVivaKit", targets: ["ClasseVivaKit"])
    ],
    targets: [
        .target(name: "ClasseVivaKit"),
        .testTarget(
            name: "ClasseVivaKitTests",
            dependencies: ["ClasseVivaKit"],
            resources: [.copy("Fixtures")]
        )
    ]
)
