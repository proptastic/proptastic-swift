import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticInternet

/// The contract's `internet`: the top-level domains `domains()` draws under, and the edges of
/// `ipAddresses()`, in order, the mapped one kept as version 6 (decision 94).
@Suite struct InternetContractTests {
  let internet: [String: Any]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("contract/v1.json")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    let contract = try #require(json as? [String: Any])
    internet = try #require(contract["internet"] as? [String: Any])
  }

  @Test func theTopLevelDomainsAndIPEdgesAreTheContracts() throws {
    #expect(internet["topLevel"] as? [String] == topLevel)
    let edges = ipAddresses().addresses.values
    #expect(internet["ipEdges"] as? [String] == edges)
    #expect(edges.last == "::ffff:127.0.0.1", "the mapped one stays version 6")
  }
}
