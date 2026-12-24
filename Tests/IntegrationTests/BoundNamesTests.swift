import Foundation
import Testing

@testable import Proptastic

/// The contract's models as a program: `PROPTASTIC_TEST_SERVE`, the path `scripts/fetch-serve.sh`
/// prints. `off` is no path: a mutation run says it, as asking a model on every mutant takes hours.
private let serveSetting = ProcessInfo.processInfo.environment["PROPTASTIC_TEST_SERVE"] ?? ""

private let testServe = ["", "off"].contains(serveSetting) ? nil : serveSetting

/// Whether these tests run: where a serve is given, and always in CI on Linux, which fails them
/// without one. There's none for some systems, so elsewhere they're reported skipped.
private let serveRuns: Bool = {
  #if os(Linux)
    let expected = ProcessInfo.processInfo.environment["CI"] != nil && serveSetting != "off"
  #else
    let expected = false
  #endif
  return testServe != nil || expected
}()

/// Numbers a mistake hides near, in any type: each bound and 120 past it, three either side of each
/// power of two from 2^14, with either sign, and where five digits become six. Drawn evenly, a
/// number almost never lands on one.
private func edges<Whole: FixedWidthInteger>(_ type: Whole.Type) -> [Whole] {
  let near = (0...120).flatMap { away in
    [
      Whole.max.subtractingReportingOverflow(Whole(away)).partialValue,
      Whole.min.addingReportingOverflow(Whole(away)).partialValue,
    ]
  }
  let powers = (14..<max(14, Whole.bitWidth)).flatMap { power in
    (-3...3).flatMap { away in
      let number = (Whole(1) << power) &+ Whole(truncatingIfNeeded: away)
      return [number, 0 &- number]
    }
  }
  let digits = (99_990...100_010).flatMap { number in
    [Whole(exactly: number), Whole(exactly: -number)].compactMap(\.self)
  }
  return Set(near + powers + digits).sorted()
}

/// Whole numbers of a type, half of them at its edges.
private func numbers<Whole: FixedWidthInteger>(_ type: Whole.Type) -> Property<Whole> {
  forAll(oneOf(integers(type), elements(edges(type)))).tries(10_000)
}

/// Follows the contract's model of decision 188: how a failure shows a number, and its pin line's.
private func followed<Whole: FixedWidthInteger & Encodable & Sendable>(_ type: Whole.Type)
  async throws
{
  let serve = try #require(testServe, "CI gives PROPTASTIC_TEST_SERVE")
  var numbers = numbers(type)
  if Whole.bitWidth <= 16 {
    numbers = numbers.unreachable("bound", "8 and 16 bits stay decimal")
      .unreachable("hex", "8 and 16 bits stay decimal")
  }
  await numbers.follows(command(serve, "decision-188", "swift", "\(type)")) { number in
    [WholeNumbers.shown(number), WholeNumbers.source(number)]
  }
}

/// Every type's numbers are written as the contract's model writes them (decision 188), at its
/// edges and between.
@Suite(
  .enabled(
    if: serveRuns,
    "PROPTASTIC_TEST_SERVE names no serve: sh scripts/fetch-serve.sh contract/serve/SHA256SUMS"))
struct BoundNamesTests {
  @Test func int8() async throws { try await followed(Int8.self) }
  @Test func int16() async throws { try await followed(Int16.self) }
  @Test func int32() async throws { try await followed(Int32.self) }
  @Test func int64() async throws { try await followed(Int64.self) }
  @Test func int128() async throws { try await followed(Int128.self) }
  @Test func int() async throws { try await followed(Int.self) }
  @Test func uint8() async throws { try await followed(UInt8.self) }
  @Test func uint16() async throws { try await followed(UInt16.self) }
  @Test func uint32() async throws { try await followed(UInt32.self) }
  @Test func uint64() async throws { try await followed(UInt64.self) }
  @Test func uint128() async throws { try await followed(UInt128.self) }
  @Test func uint() async throws { try await followed(UInt.self) }

  /// The tests above can fail: a mistake in one number, named from 100 away where the rule stops at
  /// 99, is found and shrunk to that number.
  @Test func aNumberNamedFromAHundredAwayIsCaught() async throws {
    let serve = try #require(testServe, "CI gives PROPTASTIC_TEST_SERVE")
    let said = Reports()
    await numbers(Int32.self).seed(1).follows(
      reporting: Reporting(say: { text in said.add(text) }, tell: { _ in }),
      starting: { _ throws(ModelFailure) in
        try command(serve, "decision-188", "swift", "Int32").started(
          in: scratch(), models: scratch())
      },
      { number in
        number == Int32.max - 100
          ? ["Int32.max - 100", "Int32.max - 100"]
          : [WholeNumbers.shown(number), WholeNumbers.source(number)]
      })
    let failure = try #require(said.all.first)
    #expect(failure.contains("shrunk counterexample: 2147483547\n"))
  }
}
