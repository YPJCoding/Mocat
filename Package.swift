// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Mocat",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "Mocat", targets: ["Mocat"]),
    ],
    targets: [
        .target(
            name: "MocatCore",
            path: "Sources/MocatCore"
        ),
        .executableTarget(
            name: "Mocat",
            dependencies: ["MocatCore"],
            path: "Sources/Mocat"
        ),
        .testTarget(
            name: "MocatTests",
            dependencies: ["MocatCore"],
            path: "Tests/MocatTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
