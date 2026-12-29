// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "IconKit",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "IconKit", targets: ["IconKit"])],
    targets: [
        // Copy Shaders.metal as a raw resource so IconRenderer compiles it at runtime via Metal
        // without requiring a separate build-time MetalToolchain download.
        .target(name: "IconKit", resources: [.copy("Shaders.metal")]),
    ],
    swiftLanguageModes: [.v5]
)
