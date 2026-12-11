// swift-tools-version:5.9
//
// ClasslyCore holds everything that does not need UIKit, SwiftUI or WidgetKit:
// models, the schedule engine, notification planning, widget timeline planning,
// validation, formatting and App Group storage. It is shared by the app and the
// widget extension, and its tests run with `swift test` on macOS (and on any
// platform with a Swift toolchain), without a simulator.

import PackageDescription

let package = Package(
    name: "ClasslyCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "ClasslyCore", targets: ["ClasslyCore"])
    ],
    targets: [
        .target(name: "ClasslyCore"),
        .testTarget(name: "ClasslyCoreTests", dependencies: ["ClasslyCore"])
    ]
)
