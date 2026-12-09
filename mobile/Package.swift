// swift-tools-version:5.9
import Foundation
import PackageDescription

// Harmony mounts the shared view tree through a plain C ABI (a filesystem path
// in, a retained handle out). Gate it with the same env var the Harmony Swift
// build sets, so Android/macOS/iOS builds are byte-for-byte unaffected.
let buildForHarmony = ProcessInfo.processInfo.environment["CROSS_SWIFTUI_HARMONY"] == "1"
let harmonySwiftSettings: [SwiftSetting] = buildForHarmony ? [.define("PHOTOCRAFT_HARMONY")] : []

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
            swiftSettings: harmonySwiftSettings,
            linkerSettings: [
                .unsafeFlags(["-L.rust"], .when(platforms: [.android])),
                .linkedLibrary("photocraft_mobile_ffi", .when(platforms: [.android])),
                .linkedLibrary("cxxshim", .when(platforms: [.android]))
            ]
        )
    ]
)
