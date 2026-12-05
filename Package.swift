// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Saystroke",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Saystroke",
            path: "Sources/Saystroke",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Speech"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("ApplicationServices"),
            ]
        )
    ]
)
