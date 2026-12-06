// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "xclock",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "xclock", targets: ["xclock"])
    ],
    targets: [
        .executableTarget(
            name: "xclock",
            path: "Sources/xclock",
            resources: [
                .copy("Resources/china_holidays.json"),
                .copy("Resources/solar_terms.json"),
                .copy("Resources/timezone_names.json"),
                .copy("Resources/AppIcons")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            // SwiftPM records the deployment target as the SDK version, which makes AppKit run the app in its
            // pre-macOS 26 compatibility look. Stating the real SDK gives windows their Liquid Glass chrome.
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-platform_version", "-Xlinker", "macos", "-Xlinker", "15.0", "-Xlinker", "26.0"])
            ]
        ),
        .testTarget(
            name: "xclockTests",
            dependencies: ["xclock"],
            path: "Tests/xclockTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
