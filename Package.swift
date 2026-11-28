// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AirChalk",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "AirChalk", targets: ["AirChalk"])
    ],
    targets: [
        .target(
            name: "AirChalkCore",
            path: "Sources/AirChalkCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreImage"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "AirChalk",
            dependencies: ["AirChalkCore"],
            path: "Sources/AirChalk"
        ),
        .testTarget(
            name: "AirChalkTests",
            dependencies: ["AirChalkCore"],
            path: "Tests/AirChalkTests"
        )
    ]
)
