// swift-tools-version: 6.2
// A package that builds its models as the docs say, for `scripts/models-check.sh`, which copies it
// beside a link named `proptastic` to this repository and a spec, models/tla/Counter.tla: `swift
// run Models` runs `Models.build()` from an executable that depends on `ProptasticModels` alone,
// as one must on macOS, where an executable can't load Testing or XCTest; and its test runs
// `Models.check()`, which fails while the graph there isn't the one TLC dumps.
import PackageDescription

let package = Package(
  name: "models",
  platforms: [.macOS(.v15), .iOS(.v18)],
  dependencies: [.package(path: "../proptastic")],
  targets: [
    .executableTarget(
      name: "Models",
      dependencies: [.product(name: "ProptasticModels", package: "proptastic")]
    ),
    .testTarget(
      name: "ModelsTests",
      dependencies: [.product(name: "Proptastic", package: "proptastic")]
    ),
  ]
)
