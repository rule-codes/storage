// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "storage",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Storage", targets: ["Storage"]),
        .library(name: "Storage Test Support", targets: ["Storage Test Support"]),
    ],
    traits: [
        .trait(name: "Generational", description: "Generational integration"),
        .trait(name: "Memory", description: "Memory integration"),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/span", branch: "main"),
        .package(url: "https://github.com/rule-codes/tagged", branch: "main"),
        .package(url: "https://github.com/rule-codes/index", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/ordinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/store", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/memory",
            branch: "main",
            traits: [
                .trait(name: "MemorySmall", condition: .when(traits: ["Memory"])),
                .trait(name: "MemoryInline", condition: .when(traits: ["Memory"])),
                .trait(name: "MemoryAllocatorArena", condition: .when(traits: ["Memory"])),
            ]
        ),
        .package(url: "https://github.com/rule-codes/random", branch: "main"),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
    ],
    targets: [
        .target(
            name: "Storage",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Index", package: "index"),
                .product(name: "Memory", package: "memory"),
                .product(name: "Ordinal", package: "ordinal"),
                .product(name: "Span", package: "span"),
                .product(name: "Store", package: "store"),
                .product(name: "Tagged", package: "tagged"),
            ],
            path: "Sources/Storage"
        ),
        .target(
            name: "Storage Test Support",
            dependencies: [
                .product(name: "Index Test Support", package: "index"),
                .product(name: "Store Test Support", package: "store"),
                .target(name: "Storage"),
            ],
            path: "Tests/Support"
        ),
        .target(
            name: "Storage Test Shims",
            path: "Sources/Storage Test Shims"
        ),
        .testTarget(
            name: "Storage Tests",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Index", package: "index"),
                .product(name: "Memory", package: "memory"),
                .product(name: "Memory Small", package: "memory"),
                .product(name: "Ordinal", package: "ordinal"),
                .product(name: "Store", package: "store"),
                .product(name: "Tagged", package: "tagged"),
                .target(name: "Storage"),
                .target(name: "Storage Test Shims"),
                .target(name: "Storage Test Support"),
                .product(name: "Random", package: "random", condition: .when(traits: ["Generational"])),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ],
            path: "Tests/Storage Tests"
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
