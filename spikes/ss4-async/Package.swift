// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "ss4-async",
  platforms: [.macOS(.v15)],
  targets: [
    .target(name: "Spike"),
    .testTarget(name: "AsyncTests", dependencies: ["Spike"]),
  ]
)
