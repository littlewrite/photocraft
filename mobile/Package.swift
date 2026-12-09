// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PhotoCraftMobile",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PhotoCraftMobile", type: .dynamic, targets: ["PhotoCraftMobile"])
    ],
    dependencies: [
        .package(name: "CrossSwiftUI", path: "../../crossswift")
    ],
    targets: [
        .target(
            name: "PhotoCraftMobile",
            dependencies: [
                .product(name: "SwiftUI", package: "CrossSwiftUI")
            ],
            linkerSettings: [
                .unsafeFlags(["-L.rust"], .when(platforms: [.android])),
                .linkedLibrary("photocraft_mobile_ffi", .when(platforms: [.android])),
                .linkedLibrary("cxxshim", .when(platforms: [.android]))
            ]
        )
    ]
)
