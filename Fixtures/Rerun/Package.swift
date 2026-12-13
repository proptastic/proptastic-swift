// swift-tools-version: 6.2
// A package whose properties fail, two under Swift Testing and two under XCTest, for
// `scripts/rerun-check.sh`, which copies it beside a link named `proptastic` to this repository:
// the rerun line one of each prints must run that one test alone, and fail it again from the same
// seed (decision 16).
import PackageDescription

let package = Package(
  name: "rerun",
  platforms: [.macOS(.v15), .iOS(.v18)],
  dependencies: [.package(path: "../proptastic")],
  targets: [
    .testTarget(
      name: "RerunTests",
      dependencies: [.product(name: "Proptastic", package: "proptastic")]
    )
  ]
)
