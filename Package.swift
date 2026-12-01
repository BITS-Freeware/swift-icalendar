// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ICALendar",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "ICALendar", targets: ["ICALendar"]),
    ],
    targets: [
        .target(name: "ICALendar"),
        .testTarget(name: "ICALendarTests", dependencies: ["ICALendar"]),
    ]
)
