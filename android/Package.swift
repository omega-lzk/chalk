// swift-tools-version: 6.2
// This is a Skip (https://skip.dev) package.
import PackageDescription

let package = Package(
    name: "chalk-android",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ChalkProbe", type: .dynamic, targets: ["ChalkProbe"]),
    ],
    dependencies: [
        // Versioni bloccate su quelle dell'ultima build riuscita (4/12): skip 1.9.26 e skip-ui 1.68 chiedono compileSdk 37.1
        // e la build si rompe (checkDebugAarMetadata). skip-ui, skip-model e skip-unit non si usano direttamente:
        // stanno qui solo per fissarne la versione. Per aggiornare, togliere i blocchi e provare la workflow.
        .package(url: "https://github.com/skiptools/skip.git", exact: "1.9.24"),
        .package(url: "https://github.com/skiptools/skip-fuse-ui.git", exact: "1.20.0"),
        .package(url: "https://github.com/skiptools/skip-ui.git", exact: "1.67.0"),
        .package(url: "https://github.com/skiptools/skip-model.git", exact: "1.8.1"),
        .package(url: "https://github.com/skiptools/skip-unit.git", exact: "1.8.2"),
        .package(path: "../ClasseVivaKit"),
        .package(url: "https://github.com/skiptools/skip-keychain.git", "0.0.0"..<"2.0.0"),
        .package(url: "https://github.com/skiptools/skip-kit.git", "0.0.0"..<"2.0.0"),
        .package(url: "https://github.com/skiptools/skip-calendar.git", "0.0.0"..<"2.0.0"),
        .package(url: "https://github.com/skiptools/skip-authentication-services.git", "0.0.0"..<"2.0.0"),
        .package(url: "https://github.com/skiptools/skip-web.git", "0.0.0"..<"2.0.0")
    ],
    targets: [
        .target(name: "ChalkProbe", dependencies: [
            .product(name: "SkipFuseUI", package: "skip-fuse-ui"),
            .product(name: "ClasseVivaKit", package: "ClasseVivaKit"),
            .product(name: "SkipKeychain", package: "skip-keychain"),
            .product(name: "SkipKit", package: "skip-kit"),
            .product(name: "SkipCalendar", package: "skip-calendar"),
            .product(name: "SkipAuthenticationServices", package: "skip-authentication-services"),
            .product(name: "SkipWeb", package: "skip-web")
        ], resources: [.process("Resources")], plugins: [.plugin(name: "skipstone", package: "skip")]),
    ]
)
