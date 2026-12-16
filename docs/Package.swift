// swift-tools-version: 6.2
// The Swift code proptastic's docs show, compiled and run, and what it prints.
import Foundation
import PackageDescription

/// The repository's root, the library this package depends on by path: named by its folder, as
/// SwiftPM names a package it reaches by path, whatever the clone is called.
let library = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().lastPathComponent

let package = Package(
  name: "docs",
  platforms: [.macOS(.v15), .iOS(.v18)],
  dependencies: [.package(path: "..")],
  targets: [
    .target(name: "Sort", swiftSettings: [.treatAllWarnings(as: .error)]),
    // The quickstart's sort as its last step fixes it.
    .target(name: "SortFixed", swiftSettings: [.treatAllWarnings(as: .error)]),
    .testTarget(
      name: "SortTests",
      dependencies: ["Sort", "SortFixed", .product(name: "Proptastic", package: library)],
      swiftSettings: [.treatAllWarnings(as: .error)]
    ),
    // What holds the pages to this package: every snippet and capture exported to swift.json,
    // and each property that fails on purpose run alone, what it printed held.
    .testTarget(name: "DocsTests", swiftSettings: [.treatAllWarnings(as: .error)]),
  ]
)
