// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-3.0-or-later
import PackageDescription

let package = Package(
    name: "SolarCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "SolarCore", targets: ["SolarCore"])],
    targets: [
        .target(name: "SolarCore", resources: [.process("Resources")]),
        .testTarget(name: "SolarCoreTests", dependencies: ["SolarCore"]),
    ]
)
