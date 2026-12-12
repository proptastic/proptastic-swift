// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "ss3-coverage",
  targets: [
    // The code under test: instrumented when the build passes the coverage flags.
    .target(name: "Lib"),
    // The callbacks the instrumentation calls: proptastic's one C target.
    .target(name: "Probes"),
    .testTarget(name: "CoverageTests", dependencies: ["Lib", "Probes"]),
  ]
)
