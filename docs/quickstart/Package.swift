// swift-tools-version: 6.2
// The quickstart's manifest, as Install has a reader write it: a package of their own, with
// proptastic for its tests. Its URL isn't fetched here; DocsTests holds what SwiftPM reads of it
// to this repository's own manifest.
// snippet: install-manifest
import PackageDescription

let package = Package(
  name: "Sort",
  platforms: [.macOS(.v15), .iOS(.v18)],
  products: [.library(name: "Sort", targets: ["Sort"])],
  dependencies: [
    .package(
      url: "https://github.com/proptastic/proptastic-swift.git", from: "1.3.0")
  ],
  targets: [
    .target(name: "Sort"),
    .testTarget(
      name: "SortTests",
      dependencies: [
        "Sort",
        .product(name: "Proptastic", package: "proptastic-swift"),
      ]
    ),
  ]
)
// end snippet
