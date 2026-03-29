// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "RingMyMac",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "RingMyMac",
            path: "Sources/SlapMac",
            resources: [
                .copy("Resources"),
            ],
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
            ]
        ),
    ]
)
