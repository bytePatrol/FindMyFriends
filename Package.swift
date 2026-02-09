// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FindMyTracker",
    platforms: [
        .macOS(.v13)
    ],
    dependencies: [
        .package(url: "https://github.com/emqx/CocoaMQTT.git", from: "2.1.6"),
    ],
    targets: [
        .executableTarget(
            name: "FindMyTracker",
            dependencies: [
                .product(name: "CocoaMQTT", package: "CocoaMQTT"),
            ],
            path: "Sources/FindMyTracker",
            exclude: ["Resources/Info.plist", "Resources/FindMyTracker.entitlements"]
        ),
    ]
)
