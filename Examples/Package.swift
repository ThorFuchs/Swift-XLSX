// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0

import PackageDescription

let package = Package(
    name: "Examples",
    platforms: [.macOS(.v15)],
    dependencies: [.package(path: "..")],
    targets: [
        .executableTarget(name: "Products", dependencies: [.product(name: "XLSX", package: "Swift-XLSX")]),
        .executableTarget(name: "Compare", dependencies: [.product(name: "XLSX", package: "Swift-XLSX")]),
    ]
)
