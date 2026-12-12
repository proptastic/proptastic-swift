// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "ss2-traps",
  targets: [
    .target(name: "Spike"),
    .testTarget(name: "TrapTests", dependencies: ["Spike"]),
  ]
)
