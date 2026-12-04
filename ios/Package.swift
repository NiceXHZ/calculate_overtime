// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OvertimeCore",
    platforms: [.macOS(.v13), .iOS("27.0")],
    products: [.library(name: "OvertimeCore", targets: ["OvertimeCore"])],
    targets: [
        .target(name: "OvertimeCore", path: "Core"),
        .testTarget(name: "OvertimeCoreTests", dependencies: ["OvertimeCore"], path: "Tests")
    ]
)
