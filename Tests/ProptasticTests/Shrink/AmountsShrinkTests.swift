import Testing

@testable import Proptastic

/// Two numbers whose sum is what fails.
private struct Two: Sendable {
  let left: Int64
  let right: Int64

  var sumsTo1000: Bool { left + right == 1_000 }
  var overflows: Bool { left.addingReportingOverflow(right).overflow }
}

/// What `from` shrinks to where `fails` says, as a run shrinks it.
private func shrunk(
  _ pairs: some Domain<Two>, from: [Choice], _ fails: @escaping (Two) -> Bool
) async throws -> Shrunk {
  let run = { (source: Source) -> ShrinkTest.Ran in
    let failed = fails(source.draw(pairs, in: .draw))
    return failed ? .failed(source.typed) : .passed(source.typed)
  }
  let first = run(.spanned(from))
  #expect(first.failed)
  return await shrunkRelated(
    try #require(first.drawn), seeing: .replaying { source in run(source()) })
}

private func numbers(_ least: Int64, _ most: Int64 = .max) -> Integers<Int64> {
  integers(Int64.self).atLeast(least).atMost(most)
}

private func pairs(_ left: Integers<Int64>, _ right: Integers<Int64>) -> some Domain<Two> {
  domain(left, right) { left, right in Two(left: left, right: right) }
}

/// The contract's scenario `name`, shrunk from `from`; nil where this test has none.
private func scenario(_ name: String, from: [Choice]) async throws -> Shrunk? {
  switch name {
  case "a pair that overflows":
    return try await shrunk(pairs(numbers(1), numbers(0)), from: from, \.overflows)
  case "from 1 and from 0":
    return try await shrunk(pairs(numbers(1, 1_000), numbers(0, 1_000)), from: from, \.sumsTo1000)
  case "one below 0":
    let signed = numbers(-1_000, 1_000)
    return try await shrunk(pairs(signed, numbers(0, 1_000)), from: from, \.sumsTo1000)
  case "unlike mosts":
    return try await shrunk(pairs(numbers(1, 999), numbers(1, 1_000)), from: from, \.sumsTo1000)
  case "unlike types":
    let narrow = integers(Int32.self).atLeast(0).atMost(1_000)
    let unlike = domain(numbers(1, 1_000), narrow) { left, right in
      Two(left: left, right: Int64(right))
    }
    return try await shrunk(unlike, from: from, \.sumsTo1000)
  default: return nil
  }
}

/// Which two numbers trade an amount, though they start at different minimums (decision 216).
@Suite struct AmountsShrinkTests {
  /// Only a number that is one choice trades: one of more than 64 bits is two, so its first
  /// isn't the number.
  @Test func aNumberThatIsntOneChoiceHasNoAmount() {
    let source = Source.random(0x5eed)
    let wide = source.draw(integers(UInt128.self).atMost(1 << 100))
    #expect(source.mark > 1, "\(wide) is one choice")
    #expect(source.amounts.isEmpty)
    _ = source.draw(numbers(0))
    #expect(source.amounts.count == 1)
  }

  @Test func aPartOfAnotherDomainHasNoAmount() {
    let source = Source.random(0x5eed)
    let port = integers(Int.self).atLeast(0).atMost(65_535)
    _ = source.draw(port.withoutWidths())
    #expect(source.amounts.isEmpty)
    _ = source.draw(port)
    #expect(source.amounts.count == 1)
  }

  /// The contract's own shrinks, which every edition's test holds to.
  @Test func aShrinkIsEveryEditionsShrink() async throws {
    let shrinks = try contractSection("shrinks", "amounts", "shrinks")
    #expect(shrinks.count == 5)
    for each in shrinks {
      let name = try #require(each["name"] as? String)
      let start = try Choices(parsing: try #require(each["from"] as? String)).choices
      let ended = try #require(try await scenario(name, from: start), "\(name)")
      #expect(Choices(ended.choices.choices).text == each["found"] as? String, "\(name)")
      #expect(ended.runs == each["runs"] as? Int, "\(name)")
      #expect(ended.steps == each["steps"] as? Int, "\(name)")
    }
  }
}
