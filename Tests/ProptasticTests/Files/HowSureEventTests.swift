import Foundation
import Testing

@testable import Proptastic

/// What a pass's `event` says of how sure it is: its `howSure`, nil when it has none.
struct SaidSure: Equatable {
  var passed: Int
  var unit: String
  var bound: Double

  init(passed: Int, unit: String, bound: Double) {
    self.passed = passed
    self.unit = unit
    self.bound = bound
  }

  init?(_ event: [String: Any]) throws {
    guard let said = event["howSure"] else { return nil }
    let sure = try #require(said as? [String: Any])
    #expect(sure.count == 3)
    passed = try #require(sure["passed"] as? Int)
    unit = try #require(sure["unit"] as? String)
    bound = try #require(sure["bound"] as? Double)
  }

  /// `passed` `unit` drawn at random, none failing, with the bound worked from them.
  static func of(_ passed: Int, _ unit: String) -> SaidSure {
    SaidSure(passed: passed, unit: unit, bound: 1 - pow(0.05, 1 / Double(passed)))
  }

  /// The `how sure:` line a pass prints from these numbers, after a claim: what the event must
  /// agree with.
  var line: String {
    let counted = unit == "tries" ? "tries" : "runs"
    let drawn = unit == "tries" ? "inputs" : "runs"
    return "  how sure: 0 of \(grouped(passed)) \(counted) failed, so under "
      + "\(HowSure.under(bound))% of \(drawn) drawn this way fail it (95% confidence)"
  }
}

/// A tally's steps that never fail: `add` 1 to 5.
private func adding() -> Steps<Tally> {
  steps { Tally() }
    .step("add", integers(Int64.self).atLeast(1).atMost(5)) { tally, amount in tally.add(amount) }
}

@Suite struct HowSureEventTests {
  /// The event `property`, seeded 0x5eed, leaves in a package of its own when it passes.
  func passed(_ property: Property<UInt64>, _ body: @escaping (UInt64) throws -> Void = { _ in })
    async throws -> [String: Any]
  {
    let package = try Package()
    let said = await reported { reporting in
      await property.seed(0x5eed).check(reporting: reporting, keeping: package.origin, body)
    }
    #expect(said.isEmpty)
    let event = try package.event()
    #expect(event["reason"] as? String == "property-passed")
    return event
  }

  @Test func aPasssEventSaysHowSureItIsOfItsTries() async throws {
    let event = try await passed(forAll(Digits()).tries(20))
    let sure = try #require(try SaidSure(event))
    #expect(sure == .of(20, "tries"))
    #expect(abs(sure.bound - 0.139_108) < 0.000_001)
    #expect(
      sure.line
        == "  how sure: 0 of 20 tries failed, so under 14% of inputs drawn this way fail it (95% "
        + "confidence)")
  }

  @Test func aPassThatDrewNothingAtRandomSaysNothingOfHowSure() async throws {
    #expect(try SaidSure(try await passed(forAll(Digits()).example(3).tries(0))) == nil)
    #expect(try SaidSure(try await passed(forAll(Digits()).exhaustively())) == nil)
  }

  @Test func corpusEntriesAndTargetedTriesArentDrawnAtRandom() async throws {
    let package = try Package()
    let kept = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"),
      key: "ProptasticTests.HowSureEventTests/corpusEntriesAndTargetedTriesArentDrawnAtRandom()",
      shape: "ProptasticTests.Digits")
    for text in ["1/9", "2/9"] { try kept.add(try choices(text), input: text) }
    _ = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).tries(6).check(
        reporting: reporting, keeping: package.origin
      ) { _ in }
    }
    let event = try package.event()
    #expect(event["corpus"] as? Int == 2)
    #expect(try SaidSure(event) == .of(4, "tries"))
    // From a quarter of the way in, each try climbs from the best scored: 5 of 20 are drawn.
    let targeted = try await passed(forAll(Digits()).tries(20)) { digit in target(Double(digit)) }
    #expect(try SaidSure(targeted) == .of(5, "tries"))
  }

  @Test func aStatefulTestsPassCountsRuns() async throws {
    let package = try Package()
    let said = await reported { reporting in
      await forAll(adding()).seed(0x5eed).tries(7).check(
        reporting: reporting, keeping: package.origin)
    }
    #expect(said.isEmpty)
    #expect(try SaidSure(try package.event()) == .of(7, "runs"))
  }

  @Test func stepsOnThreadsCountThreadedRuns() async throws {
    let package = try Package()
    let said = await reported { reporting in
      await forAll(adding()).threads(2).seed(0x5eed).tries(3).check(
        reporting: reporting, keeping: package.origin)
    }
    #expect(said.isEmpty)
    #expect(try SaidSure(try package.event()) == .of(3, "threadedRuns"))
  }
}
