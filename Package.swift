// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Farol",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "farold", targets: ["Farol"])],
    targets: [
        .executableTarget(name: "Farol", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "FarolTests", dependencies: ["Farol"], path: "tests/FarolTests"),
    ]
)
