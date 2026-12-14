import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticPaths

/// What Java's edition draws from each text of choices under each profile, and the plain choices
/// it says for each path, kept in `Fixtures/Paths/goldens.json` as the Rust edition keeps them:
/// the same choices draw the same path in every edition (decision 136).
@Suite struct PathsGoldensTests {
  let goldens: [String: Any]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("Fixtures/Paths/goldens.json")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    goldens = try #require(json as? [String: Any])
  }

  /// Each profile, by the name its goldens have.
  let profiles: [(name: String, profile: PathProfile)] = [
    ("POSIX", .posix), ("WINDOWS", .windows), ("PORTABLE", .portable),
  ]

  @Test func theSameChoicesDrawWhatJavasEditionDraws() throws {
    for (name, profile) in profiles {
      let draws = try #require(goldens["\(name)_DRAWS"] as? [[String]])
      #expect(draws.count > 200)
      for draw in draws {
        let path = try replayed(paths(profile), draw[0]).value
        #expect(sameText(path, draw[1]), "\(name): \(draw[0])")
      }
    }
  }

  @Test func thePlainChoicesAreJavas() throws {
    for (name, profile) in profiles {
      let plain = try #require(goldens["\(name)_PLAIN"] as? [[Any]])
      #expect(plain.count > 40)
      for golden in plain {
        let path = try #require(golden[0] as? String)
        let said = paths(profile).plainChoices(of: path).map(textOf)
        #expect(said == golden[1] as? String, "\(name): \(path)")
      }
    }
  }
}
