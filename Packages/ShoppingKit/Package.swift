// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ShoppingKit",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ShoppingCore", targets: ["ShoppingCore"]),
        .library(name: "ShoppingStore", targets: ["ShoppingStore"]),
        .library(name: "ShoppingFixtures", targets: ["ShoppingFixtures"]),
        .library(name: "ShoppingSync", targets: ["ShoppingSync"]),
    ],
    targets: [
        .target(name: "ShoppingCore"),
        .target(name: "ShoppingStore", dependencies: ["ShoppingCore"]),
        .target(name: "ShoppingFixtures", dependencies: ["ShoppingCore"], resources: [.process("Resources")]),
        .target(name: "ShoppingSync", dependencies: ["ShoppingCore", "ShoppingStore"]),
        .testTarget(name: "ShoppingSyncTests", dependencies: ["ShoppingSync"]),
        .testTarget(name: "ShoppingCoreTests", dependencies: ["ShoppingCore", "ShoppingFixtures"]),
        .testTarget(
            name: "ShoppingStoreTests", dependencies: ["ShoppingStore", "ShoppingFixtures"], resources: [.copy("Resources")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
