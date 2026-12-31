import Foundation
import Testing

@testable import Proptastic

/// The instant `seconds` after 1970.
private func at(_ seconds: Double) -> Date { Date(timeIntervalSince1970: seconds) }

/// 2038-01-19T03:14:08Z, the first second past what a signed 32-bit number of them since 1970
/// holds.
private let past = at(2_147_483_648)

/// 1901-12-13T20:45:52Z, the first it holds.
private let first = at(-2_147_483_648)

private func late(_ instant: Date) -> Bool { instant >= past }

/// What `from` shrinks to where `fails` says, as a run shrinks it.
private func shrunk<Drawn: Domain>(
  _ domain: Drawn, from: [Choice], _ fails: @escaping (Drawn.Value) -> Bool
) async throws -> Shrunk {
  let run = { (source: Source) -> ShrinkTest.Ran in
    let failed = fails(source.draw(domain, in: .draw))
    return failed ? .failed(source.typed) : .passed(source.typed)
  }
  let first = run(.spanned(from))
  #expect(first.failed)
  return await shrunkRelated(
    try #require(first.drawn), seeing: .replaying { source in run(source()) })
}

/// The contract's scenario `name`, shrunk from `from`; nil where this test has none.
private func scenario(_ name: String, from: [Choice]) async throws -> Shrunk? {
  let onSeconds = instants().every(.seconds(1))
  switch name {
  case "one side": return try await shrunk(onSeconds, from: from, late)
  case "either side":
    return try await shrunk(onSeconds, from: from) { at in late(at) || at < first }
  case "past the shorter side":
    // 2030-01-01T00:00:00Z.
    return try await shrunk(onSeconds.atLeast(at(1_893_456_000)), from: from, late)
  case "any time": return try await shrunk(instants(), from: from, late)
  case "a bound's own day":
    // 2038-01-20T00:00:00Z.
    return try await shrunk(onSeconds.atMost(at(2_147_558_400)), from: from, late)
  case "two instants":
    let both = domain(onSeconds, onSeconds) { one, two in [one, two] }
    return try await shrunk(both, from: from) { both in both.allSatisfy(late) }
  case "the anchor's own day":
    // 2001-01-01T23:59:59Z.
    return try await shrunk(onSeconds, from: from) { day in day >= at(978_393_599) }
  case "before 2001": return try await shrunk(onSeconds, from: from) { at in at < first }
  default: return nil
  }
}

/// How far an instant shrinks across midnight (decision 227).
@Suite struct InstantsShrinkTests {
  /// The contract's own shrinks, which every edition's test holds to.
  @Test func aShrinkIsEveryEditionsShrink() async throws {
    let shrinks = try contractSection("shrinks", "instants", "shrinks")
    #expect(shrinks.count == 8)
    for each in shrinks {
      let name = try #require(each["name"] as? String)
      let start = try Choices(parsing: try #require(each["from"] as? String)).choices
      let ended = try #require(try await scenario(name, from: start), "\(name)")
      #expect(Choices(ended.choices.choices).text == each["found"] as? String, "\(name)")
      #expect(ended.runs == each["runs"] as? Int, "\(name)")
      #expect(ended.steps == each["steps"] as? Int, "\(name)")
    }
  }

  /// An edge's member says nothing of the day before, and a run that keeps no spans keeps no days.
  @Test func onlyADayDrawnFromItsPlaceIsSaid() throws {
    let days = { (source: Source) -> [Int] in
      _ = source.draw(instants())
      return source.typed.days
    }
    let plain = try Choices(parsing: "0/0 5/73413 7/86399 0/1").choices
    let edge = try Choices(parsing: "1/1 0/6 0/1 7/86399 0/1").choices
    #expect(days(.spanned(plain)) == [1])
    #expect(days(.spanned(edge)).isEmpty)
    #expect(days(.replay(plain)).isEmpty)
  }
}
