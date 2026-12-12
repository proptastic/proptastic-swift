// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "ss1-check",
  products: [.library(name: "Spike", targets: ["Spike"])],
  targets: [
    .target(name: "Spike"),
    .testTarget(name: "SwiftTestingTests", dependencies: ["Spike"]),
    .testTarget(name: "XCTestTests", dependencies: ["Spike"]),
  ]
)
