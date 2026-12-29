// swift-tools-version: 6.2
// How long the library takes to run a property, scenario by scenario: `just bench`.
import Foundation
import PackageDescription

/// The repository's root, the library this package depends on by path: named by its folder, as
/// SwiftPM names a package it reaches by path, whatever the clone is called.
let library = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().lastPathComponent

let package = Package(
  name: "bench",
  platforms: [.macOS(.v15), .iOS(.v18)],
  dependencies: [.package(path: "..")],
  targets: [
    // A test target, not an executable: proptastic links Testing and XCTest, which an ordinary
    // executable can't load on macOS, and a test bundle is where a person's properties run.
    .testTarget(
      name: "BenchTests",
      dependencies: [.product(name: "Proptastic", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]
    )
  ]
)
