// swift-tools-version: 6.2
// A package that depends on proptastic and on swift-syntax itself, as a package with macros of its
// own does, for `scripts/syntax-check.sh`, which copies it beside a link named `proptastic` to
// this repository and writes its own swift-syntax requirement in place of `exact: "0.0.0"`:
// SwiftPM must find one swift-syntax that both requirements allow.
import PackageDescription

let package = Package(
  name: "dependant",
  platforms: [.macOS(.v15), .iOS(.v18)],
  dependencies: [
    .package(path: "../proptastic"),
    .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "0.0.0"),
  ],
  targets: [
    .testTarget(
      name: "DependantTests",
      dependencies: [
        .product(name: "Proptastic", package: "proptastic"),
        .product(name: "ProptasticMacros", package: "proptastic"),
        .product(name: "SwiftSyntax", package: "swift-syntax"),
      ]
    )
  ]
)
