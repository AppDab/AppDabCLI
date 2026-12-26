// swift-tools-version: 6.2.3

import PackageDescription

let package = Package(
    name: "AppDabCLI",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "dab", targets: ["AppDabCLI"]),
        .executable(name: "dab-mcp", targets: ["AppDabMCP"]),
        .library(name: "AppDabCLIKit", targets: ["AppDabCLIKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/AppDab/AppDabKit", branch: "main"),
        .package(url: "https://github.com/MortenGregersen/AppStoreConnectKit", from: "5.0.0"),
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.7.0"),
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", from: "1.0.0"),
    ],
    targets: [
        .executableTarget(name: "AppDabCLI", dependencies: [
            "AppDabCLIKit",
            "AppDabStandalone",
        ]),
        .executableTarget(name: "AppDabMCP", dependencies: [
            "AppDabMCPServer",
            "AppDabStandalone",
        ]),
        .target(name: "AppDabStandalone", dependencies: [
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
        .testTarget(name: "AppDabStandaloneTests", dependencies: [
            "AppDabStandalone",
            .product(name: "AppDabAutomation", package: "AppDabKit"),
            .product(name: "ConnectAccounts", package: "AppStoreConnectKit"),
            .product(name: "ConnectKeychain", package: "AppStoreConnectKit"),
        ]),
    ],
)
