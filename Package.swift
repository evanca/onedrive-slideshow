// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OneDriveSlideshow",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "OneDriveSlideshow", targets: ["OneDriveSlideshow"])],
    targets: [
        .executableTarget(name: "OneDriveSlideshow"),
        .testTarget(name: "OneDriveSlideshowTests", dependencies: ["OneDriveSlideshow"])
    ]
)
