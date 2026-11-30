// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ChalkKit",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [
        .library(name: "ChalkKit", targets: ["ChalkKit"])
    ],
    targets: [
        // Every training rule lives here. Imports Foundation and nothing else:
        // no SwiftData, no HealthKit, no SwiftUI, and no Date(). Time is passed in.
        .target(name: "ChalkKit"),
        .testTarget(name: "ChalkKitTests", dependencies: ["ChalkKit"])
    ]
)
