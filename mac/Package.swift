// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "TimePocket",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "TimePocket", targets: ["TimePocket"])],
    targets: [
        .executableTarget(name: "TimePocket", linkerSettings: [.linkedLibrary("sqlite3"), .linkedFramework("Carbon")]),
        .testTarget(name: "TimePocketTests", dependencies: ["TimePocket"])
    ]
)
