// Install: the manifest it has a reader write, `quickstart/Package.swift`. Its URL isn't fetched
// until a release is tagged, so it's held to what SwiftPM reads of it: the manifest compiles, its
// dependency is this repository from the release on, its test target takes the product this
// repository's manifest names, and it asks for macOS and iOS as this repository's manifest does:
// the systems most readers test on, the install page saying what to add for tvOS, watchOS or
// visionOS.
import Foundation
import Testing

@Suite struct InstallTests {
  @Test func theManifestIsOneThisRepositoryServes() throws {
    let manifest = try dumped(Docs.root.appending(path: "quickstart"))
    let library = try dumped(Docs.root.deletingLastPathComponent())
    let control = try #require(manifest.dependencies.first?.sourceControl?.first)
    #expect(
      control.location.remote.map(\.urlString)
        == ["https://github.com/proptastic/proptastic-swift.git"])
    #expect(control.requirement.range?.first?.lowerBound == "1.2.0")
    let products = manifest.targets.flatMap { target in
      target.dependencies.compactMap { $0.product?.first ?? nil }
    }
    #expect(products == ["Proptastic"])
    #expect(library.products.map(\.name).contains("Proptastic"))
    let readers = ["macos", "ios"]
    #expect(manifest.platforms == library.platforms.filter { readers.contains($0.platformName) })
  }

  /// What `swift package dump-package` reads of the manifest in `folder`, without fetching
  /// anything.
  func dumped(_ folder: URL) throws -> Manifest {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["swift", "package", "dump-package", "--package-path", folder.path]
    let printed = Pipe()
    process.standardOutput = printed
    try process.run()
    let json = printed.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return try JSONDecoder().decode(Manifest.self, from: json)
  }
}

/// The parts of a dumped manifest the test reads.
struct Manifest: Decodable {
  let platforms: [Asked]
  let dependencies: [Dependency]
  let products: [Named]
  let targets: [Target]
}

/// A platform a manifest asks for, and its oldest version.
struct Asked: Decodable, Equatable {
  let platformName: String
  let version: String
}

/// A package a manifest depends on: from a repository, where it's one.
struct Dependency: Decodable {
  let sourceControl: [SourceControl]?
}

/// Where a dependency's repository is, and the versions taken.
struct SourceControl: Decodable {
  let location: Location
  let requirement: Requirement
}

/// A repository's URLs.
struct Location: Decodable {
  let remote: [Remote]
}

/// One URL.
struct Remote: Decodable {
  let urlString: String
}

/// The versions a dependency takes: a range's lower bounds, where it's a range.
struct Requirement: Decodable {
  let range: [Bound]?
}

/// A range's lowest version.
struct Bound: Decodable {
  let lowerBound: String
}

/// A product, by its name.
struct Named: Decodable {
  let name: String
}

/// A target, by what it uses.
struct Target: Decodable {
  let dependencies: [Uses]
}

/// One thing a target uses: a product's name first, then its package's, where it's a product.
struct Uses: Decodable {
  let product: [String?]?
}
