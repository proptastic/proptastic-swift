// Install: the manifest it has a reader write, `quickstart/Package.swift`. Its URL isn't fetched
// until a release is tagged, so it's held to what SwiftPM reads of it: the manifest compiles, its
// dependency is this repository from the release on, its test target takes the product this
// repository's manifest names, and it asks for the systems this repository's manifest does.
import Foundation
import Testing

@Suite struct InstallTests {
  @Test func theManifestIsOneThisRepositoryServes() throws {
    let manifest = try dumped(Docs.root.appending(path: "quickstart"))
    let library = try dumped(Docs.root.deletingLastPathComponent())
    let dependency = try #require(manifest.dependencies.first?.sourceControl?.first)
    #expect(
      dependency.location.remote.map(\.urlString)
        == ["https://github.com/proptastic/proptastic-swift.git"])
    #expect(dependency.requirement.range?.first?.lowerBound == "1.2.0")
    let products = manifest.targets.flatMap { $0.dependencies.compactMap(\.product?.first) }
    #expect(products == ["Proptastic"])
    #expect(library.products.map(\.name).contains("Proptastic"))
    #expect(manifest.platforms == library.platforms)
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
  struct Platform: Decodable, Equatable {
    let platformName: String
    let version: String
  }

  struct Dependency: Decodable {
    struct SourceControl: Decodable {
      struct Location: Decodable {
        struct Remote: Decodable { let urlString: String }
        let remote: [Remote]
      }

      struct Requirement: Decodable {
        struct Range: Decodable { let lowerBound: String }
        let range: [Range]?
      }

      let location: Location
      let requirement: Requirement
    }

    let sourceControl: [SourceControl]?
  }

  struct Product: Decodable { let name: String }

  struct Target: Decodable {
    struct Uses: Decodable {
      /// A product's name first, then its package's.
      let product: [String?]?
    }

    let dependencies: [Uses]
  }

  let platforms: [Platform]
  let dependencies: [Dependency]
  let products: [Product]
  let targets: [Target]
}
