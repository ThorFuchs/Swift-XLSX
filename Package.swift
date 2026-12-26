// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

let package = Package(
    name: "Swift-XLSX",
    // Same floors as the other format packages. Linux needs no platform entry.
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "XLSX", targets: ["XLSX"])
    ],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-ZIP.git", .upToNextMinor(from: "0.1.0"))
    ],
    targets: [
        .target(
            name: "XLSX",
            dependencies: [
                .product(name: "ZIPFormat", package: "Swift-ZIP"),
                .product(name: "ZIPDeflate", package: "Swift-ZIP"),
            ]
        ),
        .testTarget(
            name: "XLSXTests",
            dependencies: [
                "XLSX",
                .product(name: "ZIPFormat", package: "Swift-ZIP"),
                .product(name: "ZIPDeflate", package: "Swift-ZIP"),
            ],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
