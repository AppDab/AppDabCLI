// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "AppDabCLI",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "dab", targets: ["AppDabCLI"]),
        .library(name: "AppDabCLIKit", targets: ["AppDabCLIKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/AppDab/AppDabKit", branch: "main"),
        .package(url: "https://github.com/MortenGregersen/AppStoreConnectKit", from: "4.2.0"),
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.7.0"),
        // Codex initialization compatibility: https://github.com/modelcontextprotocol/swift-sdk/pull/276
        // SDK 1.0 requires Swift Crypto 4+, incompatible with Bagbutik’s 3.x requirement.
        .package(url: "https://github.com/nstrm/swift-sdk.git", revision: "6f02d8e7b5c0795698f5a90366f2081ebc91530d"),
    ],
    targets: [
        .executableTarget(name: "AppDabCLI", dependencies: [
            "AppDabCLIKit",
            "AppDabMCPServer",
            .product(name: "AppDabAutomation", package: "AppDabKit"),
            .product(name: "AppDabServices", package: "AppDabKit"),
            .product(name: "ConnectAccounts", package: "AppStoreConnectKit"),
            .product(name: "ConnectKeychain", package: "AppStoreConnectKit"),
        ]),
        .target(name: "AppDabCLIKit", dependencies: [
            .product(name: "AppDabAutomation", package: "AppDabKit"),
            .product(name: "AppDabServices", package: "AppDabKit"),
            .product(name: "AppDabLocales", package: "AppDabKit"),
            .product(name: "ArgumentParser", package: "swift-argument-parser"),
        ]),
        .target(name: "AppDabMCPServer", dependencies: [
            .product(name: "AppDabAutomation", package: "AppDabKit"),
            .product(name: "MCP", package: "swift-sdk"),
        ]),
        .testTarget(name: "AppDabMCPServerTests", dependencies: [
            "AppDabMCPServer",
            "AppDabCLIKit",
            .product(name: "AppDabAutomation", package: "AppDabKit"),
            .product(name: "AppDabKitTestSupport", package: "AppDabKit"),
            .product(name: "AppDabServices", package: "AppDabKit"),
            .product(name: "MCP", package: "swift-sdk"),
        ]),
        .testTarget(name: "AppDabCLIKitTests", dependencies: [
            .product(name: "AppDabAutomation", package: "AppDabKit"),
            "AppDabCLIKit",
            .product(name: "AppDabServices", package: "AppDabKit"),
            .product(name: "AppDabKitTestSupport", package: "AppDabKit"),
        ]),
        .testTarget(name: "AppDabCLITests", dependencies: [
            "AppDabCLI",
            .product(name: "ConnectAccounts", package: "AppStoreConnectKit"),
            .product(name: "ConnectKeychain", package: "AppStoreConnectKit"),
        ]),
    ],
)
