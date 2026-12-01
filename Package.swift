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

        .library(name: "Storage Foundation Integration", targets: ["Storage Foundation Integration"]),
        .library(name: "Storage Test Support", targets: ["Storage Test Support"]),
    ],
    traits: [
        .trait(name: "Generational", description: "Generational integration"),
        .trait(name: "Memory", description: "Memory integration"),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
        .package(url: "https://github.com/rule-codes/buffer", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/memory-allocation",
            branch: "main",
            traits: [
                .trait(name: "MemorySmall", condition: .when(traits: ["Memory"])), .trait(name: "MemoryInline", condition: .when(traits: ["Memory"])),
                .trait(name: "MemoryAllocatorArena", condition: .when(traits: ["Memory"])),
            ]
        ),
        .package(url: "https://github.com/rule-codes/span", branch: "main"),
        .package(url: "https://github.com/rule-codes/carrier", branch: "main"),
        .package(url: "https://github.com/rule-codes/tagged", branch: "main"),
        .package(url: "https://github.com/rule-codes/index", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/ordinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/store", branch: "main"),
        .package(url: "https://github.com/rule-codes/memory", branch: "main"),
    ],
    targets: [
        .testTarget(
            name: "Absorbed swift-storage-memory Tests",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Index", package: "index"),
                .product(name: "Memory Allocator", package: "memory-allocation"),
                .product(name: "Memory Small", package: "memory-allocation"),
                .product(name: "Memory", package: "memory"),
                .product(name: "Ordinal", package: "ordinal"),
                .product(name: "Store", package: "store"),
                .product(name: "Tagged", package: "tagged"),
                .target(name: "Storage", condition: .when(traits: ["Memory"])),
            ],
            path: "Tests/Absorbed swift-storage-memory Tests"
        ),
        .testTarget(
            name: "Absorbed swift-storage-generational Tests",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Index", package: "index"),
                .product(name: "Memory Allocator Pool", package: "memory-allocation"),
                .product(name: "Memory Allocator", package: "memory-allocation"),
                .product(name: "Memory", package: "memory"),
                .product(name: "Ordinal", package: "ordinal"),
                .product(name: "Store", package: "store"),
                .product(name: "Tagged", package: "tagged"),
                .target(name: "Storage", condition: .when(traits: ["Generational"])),
            ],
            path: "Tests/Absorbed swift-storage-generational Tests"
        ),
        .target(
            name: "Storage",
            dependencies: [
                .product(name: "Standard Library Extensions Span", package: "standard-library-extensions"),
                .product(name: "Buffer", package: "buffer"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Carrier", package: "carrier"),
                .product(name: "Index", package: "index"),
                .product(name: "Memory Allocator Pool", package: "memory-allocation"),
                .product(name: "Memory Allocator Protocol", package: "memory-allocation"),
                .product(name: "Memory Allocator", package: "memory-allocation"),
                .product(name: "Memory Pool", package: "memory-allocation"),
                .product(name: "Memory", package: "memory"),
                .product(name: "Ordinal", package: "ordinal"),
                .product(name: "Span", package: "span"),
                .product(name: "Store", package: "store"),
                .product(name: "Tagged", package: "tagged"),
            ],
            path: "Sources/Storage"
        ),

        .target(
            name: "Storage Foundation Integration",
            dependencies: [
                .target(name: "Storage")
            ],
            path: "Sources/Storage Foundation Integration"
        ),
        .target(
            name: "Storage Test Support",
            dependencies: [
                .target(name: "Storage")
            ],
            path: "Tests/Support"
        ),
        .testTarget(
            name: "Storage Tests",
            dependencies: [
                .target(name: "Storage"),
                .target(name: "Storage Test Support"),
            ],
            path: "Tests/Storage Tests"
        ),

        .testTarget(
            name: "Decision Column Integration Tests",
            dependencies: [
                .target(name: "Storage", condition: .when(traits: ["Generational"])),
                .product(name: "Memory Allocator Pool", package: "memory-allocation"),
                .product(name: "Memory Allocator", package: "memory-allocation"),
                .product(name: "Memory", package: "memory"),
            ],
            path: "Tests/Decision Column Integration Tests"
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
