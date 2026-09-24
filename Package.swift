// swift-tools-version: 6.2
// Serve solo a compilare l'app da riga di comando (scripts/build-app.sh).
// Per lo sviluppo quotidiano apri ClasseViva.xcodeproj.
import PackageDescription

let package = Package(
    name: "ClasseVivaApp",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "ClasseVivaKit")
    ],
    targets: [
        .executableTarget(
            name: "ClasseViva",
            dependencies: [.product(name: "ClasseVivaKit", package: "ClasseVivaKit")],
            path: "ClasseViva",
            exclude: ["Assets.xcassets"]
        )
    ]
)
