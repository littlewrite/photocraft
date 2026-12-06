// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PhotoCraftMobileSpike",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PhotoCraftMobileSpike", type: .dynamic, targets: ["PhotoCraftMobileSpike"])
    ],
    dependencies: [
        .package(name: "CrossSwiftUI", path: "../../../crossswift")
    ],
    targets: [
        .target(
            name: "PhotoCraftMobileSpike",
            dependencies: [
                .product(name: "SwiftUI", package: "CrossSwiftUI")
            ],
            linkerSettings: [
                .unsafeFlags(["-L.rust"], .when(platforms: [.android])),
                .linkedLibrary("photocraft_mobile_spike", .when(platforms: [.android])),
                .linkedLibrary("photocraft_mobile_ffi", .when(platforms: [.android])),
                .linkedLibrary("cxxshim", .when(platforms: [.android]))
            ]
        )
    ]
)
