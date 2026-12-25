import Testing

@testable import Proptastic

/// What a property's body was given, each try in turn.
private final class Given<Value>: @unchecked Sendable {
  var tries: [Value] = []
}

extension Property {
  /// The redrawer of this property's failure on the choices `text` under `body`, each part drawn
  /// afresh `redraws` times from seed 0x5eed.
  fileprivate func redrawer(
    _ text: String, redraws: Int, _ body: @escaping (repeat each Value) throws -> Void
  ) async throws -> Redrawer {
    let choices = try Choices(parsing: text)
    let run = try seeded(Reporting { _ in })
    let input = draw(.replay(choices))
    let fault = try #require(await run.attempt(nil, { try body(repeat each input) }).fault)
    let shrunk = Explained(choices: choices, seed: Seed(0x5eed), fault: fault)
    return redrawing(shrunk, redraws: redraws, run, body)
  }
}

extension Outcome {
  /// How it failed, if it did.
  fileprivate var fault: Fault? {
    if case .failed(let fault) = self { return fault }
    return nil
  }
}

/// A byte, one choice.
private var bytes: Integers<UInt8> { integers(UInt8.self) }

/// Two bytes in a list of exactly two, no flags between them.
private var twoBytes: Lists<Integers<UInt8>> { lists(bytes).ofSize(2) }

/// Two pairs of bytes in a list of exactly two.
private var twoPairs: Lists<Made<(UInt8, UInt8)>> {
  lists(domain(bytes, bytes) { first, second in (first, second) }).ofSize(2)
}

/// `count` 32-bit zeros' choices.
private func zeros(_ count: Int) -> String {
  Array(repeating: "0/4294967295", count: count).joined(separator: " ")
}

/// The explain phase's redraws, read part by part: which parts didn't matter (decision 192) and
/// which draws follow others (decision 193), and what each try drew.
@Suite struct RedrawerTests {
  @Test func aPartThatDidntMatterHoldsItsOwnPartsAndNoOthers() async throws {
    // Parts are tried outermost first, so the second pair is found before the first's field, and
    // its own fields aren't tried.
    let firstPair = { (xs: [(UInt8, UInt8)]) in #expect(xs[0].1 < 6) }
    let earlier = try await forAll(twoPairs).redrawer(
      "0/255 6/255 0/255 0/255", redraws: 4, firstPair)
    #expect(await earlier.partsLeftOut() == [[[1], [0, 0]]])
    let three = try await forAll(lists(bytes).ofSize(3)).redrawer(
      "0/255 7/255 0/255", redraws: 4
    ) { xs in #expect(xs[1] < 7) }
    #expect(await three.partsLeftOut() == [[[0], [2]]])
  }

  /// Two bytes added up show as one item, so neither is left out where the other mattered, and the
  /// body isn't run to find that out (decision 217).
  @Test func anItemMadeFromAPartThatMatteredIsKept() async throws {
    let seen = Given<[UInt8]>()
    let small = bytes.atMost(9)
    let sums = lists(domain(small, small) { tens, ones in tens * 10 + ones }).ofSize(2)
    let made = try await forAll(sums).redrawer("1/9 0/9 0/9 0/9", redraws: 4) { xs in
      seen.tries.append(xs)
      #expect(xs[0] < 10)
    }
    seen.tries = []
    #expect(await made.partsLeftOut() == [[[1]]])
    // The first item's simplest value passes, then its tens' does; its ones cost 5, the second
    // item 5.
    #expect(seen.tries.count == 12)
  }

  /// Draws a filter rejects aren't counted, and at least half have to be: what's beside the first
  /// byte is redrawn four times, and only a 7 can be drawn there.
  @Test func anItemWhoseRestCantBeRedrawnIsKept() async throws {
    let seven = domain { source in
      let drawn = source.draw(bytes)
      return source.draw(bytes.atMost(0).filter { _ in drawn == 7 }) + drawn
    }
    let kept = try await forAll(domain(bytes, seven) { first, second in [first, second] })
      .redrawer("0/255 7/255 0/0", redraws: 4) { xs in #expect(xs[1] < 7) }
    #expect(await kept.partsLeftOut() == [[]])
  }

  /// Nor is a draw a domain stops counted, though the item reads the same in what it drew.
  @Test func anItemWhoseRestStopsWhenRedrawnIsKept() async throws {
    let seven = domain { source in
      let byte = source.draw(bytes)
      if byte != 7 { source.stop(because: "only 7") }
      return byte
    }
    let kept = try await forAll(domain(bytes, seven) { first, second in [first, second] })
      .redrawer("0/255 7/255", redraws: 4) { xs in #expect(xs[1] < 7) }
    #expect(await kept.partsLeftOut() == [[]])
  }

  /// What's beside a part is drawn afresh from a stream of its own, keyed on the run's seed and
  /// the part's place; the 0 after is the second byte's own simplest.
  @Test func whatsBesideAPartIsDrawnFromItsOwnStream() async throws {
    let seen = Given<UInt8>()
    let noted = domain { source in
      let byte = source.draw(bytes)
      seen.tries.append(byte)
      return byte
    }
    let one = try await forAll(domain(bytes, noted) { first, second in [first, second] })
      .redrawer("0/255 7/255", redraws: 3) { xs in #expect(xs[1] < 7) }
    seen.tries = []
    #expect(await one.partsLeftOut() == [[[0]]])
    #expect(seen.tries.filter { byte in byte != 7 } == [134, 191, 86, 0])
  }

  @Test func aFreeDrawsPartsAreNotTried() async throws {
    let two = forAll(twoBytes, twoBytes)
    let second = try await two.redrawer("0/255 0/255 0/255 7/255", redraws: 4) { _, ys in
      #expect(ys[1] < 7)
    }
    #expect(await second.partsLeftOut(besides: [0]) == [[], [[0]]])
    let first = try await two.redrawer("0/255 7/255 0/255 0/255", redraws: 4) { xs, _ in
      #expect(xs[1] < 7)
    }
    #expect(await first.partsLeftOut(besides: [1]) == [[[0]], []])
  }

  /// One part's tries: its simplest, then four afresh. A part that matters passes at its simplest,
  /// and one part alone isn't tried again together.
  @Test func eachPartCostsItsTriesAndNoMore() async throws {
    let seen = Given<[UInt8]>()
    let one = try await forAll(twoBytes).redrawer("0/255 7/255", redraws: 4) { xs in
      seen.tries.append(xs)
      #expect(xs[1] < 7)
    }
    seen.tries = []
    #expect(await one.partsLeftOut() == [[[0]]])
    #expect(seen.tries.count == 6)
    #expect(seen.tries.first == [0, 7])
  }

  @Test func aSetsElementsAreNeverTried() async throws {
    let seen = Given<Set<UInt8>>()
    let twoOrMore = { (xs: Set<UInt8>) in
      seen.tries.append(xs)
      #expect(xs.count < 2)
    }
    let set = try await forAll(sets(bytes)).redrawer(
      "1/1 0/255 1/1 1/255 0/1", redraws: 4, twoOrMore)
    seen.tries = []
    #expect(await set.partsLeftOut() == [[]])
    #expect(seen.tries.isEmpty)
  }

  @Test func aPartWithNoChoicesIsNotTried() async throws {
    let seen = Given<[UInt8]>()
    let fives = lists(domain { _ in UInt8(5) }).ofSize(2)
    let none = try await forAll(fives).redrawer("", redraws: 4) { xs in
      seen.tries.append(xs)
      #expect(xs.isEmpty)
    }
    seen.tries = []
    #expect(await none.partsLeftOut() == [[]])
    #expect(seen.tries.isEmpty)
  }

  /// A part shown twice changes two items: the first try that does so ends its tries.
  @Test func aPartThatChangesMoreThanOneItemStopsAtOnce() async throws {
    let seen = Given<[UInt8]>()
    let twice = forAll(twoBytes.map { xs in xs + xs })
    let doubled = try await twice.redrawer("0/255 7/255", redraws: 4) { ys in
      seen.tries.append(ys)
      #expect(ys[1] < 7)
    }
    seen.tries = []
    #expect(await doubled.partsLeftOut() == [[]])
    #expect(seen.tries.count == 3)
  }

  /// An even byte shows first and an odd one last: a part whose fresh values show in different
  /// places has no one place to leave out.
  @Test func aPartThatChangesDifferentItemsIsKept() async throws {
    let moving = forAll(
      twoBytes.map { xs in xs[0] % 2 == 0 ? [xs[0], xs[1], 0] : [0, xs[1], xs[0]] })
    let either = try await moving.redrawer("0/255 7/255", redraws: 8) { ys in
      #expect(ys[1] < 7)
    }
    #expect(await either.partsLeftOut() == [[]])
  }

  /// Every counted try fails, but a part needs half its redraws counted. The first byte's tries
  /// are 0, its simplest, then 239, 255 and 0 afresh: only 239 is counted.
  @Test func aPartMostlyDiscardedIsKept() async throws {
    let body = { (xs: [UInt8]) throws in
      try assume(xs[0] != 0 && xs[0] != 255)
      #expect(xs[1] < 7)
    }
    // One of three counted.
    let three = try await forAll(twoBytes).redrawer("5/255 7/255", redraws: 3, body)
    #expect(await three.partsLeftOut() == [[]])
    // One of two is enough.
    let two = try await forAll(twoBytes).redrawer("5/255 7/255", redraws: 2, body)
    #expect(await two.partsLeftOut() == [[[0]]])
  }

  @Test func partsThatDidntMatterAloneAreLeftOutOnlyIfTogetherTheyDont() async throws {
    let apart = try await forAll(twoBytes).redrawer("0/255 0/255", redraws: 3) { xs in
      try assume(xs[0] == 0 || xs[1] == 0)
      #expect(Bool(false))
    }
    #expect(await apart.partsLeftOut() == [[]])
    // Together, one try counted of one.
    let together = try await forAll(twoBytes).redrawer("0/255 0/255", redraws: 1) { _ in
      #expect(Bool(false))
    }
    #expect(await together.partsLeftOut() == [[[0], [1]]])
  }

  /// A try that a filter rejects, or that a domain stops, isn't counted, and never runs.
  @Test func aTryAFilterRejectsOrADomainStopsIsNotCounted() async throws {
    // Fresh bytes are seldom 5, so the filter gives up on each.
    let fives = forAll(lists(bytes.filter { byte in byte == 5 }).ofSize(2))
    let filtered = try await fives.redrawer("5/255 5/255", redraws: 3) { _ in
      #expect(Bool(false))
    }
    #expect(await filtered.partsLeftOut() == [[]])
    let stopping = domain { source in
      let byte = source.draw(bytes)
      if byte != 0 { source.stop(because: "only 0") }
      return byte
    }
    let stopped = try await forAll(lists(stopping).ofSize(2)).redrawer(
      "0/255 0/255", redraws: 3
    ) { _ in #expect(Bool(false)) }
    #expect(await stopped.partsLeftOut() == [[]])
  }

  @Test func onlyOneItemOfOneDrawChangedCanBeLeftOut() async throws {
    let redrawer = try await forAll(twoBytes).redrawer("0/255 7/255", redraws: 1) { xs in
      #expect(xs[1] < 7)
    }
    let forms: [Spelled] = [
      .items(open: "[", items: [.text("1"), .text("2")], close: "]"), .text("x"),
    ]
    let first: [Spelled] = [
      .items(open: "[", items: [.text("9"), .text("2")], close: "]"), .text("x"),
    ]
    let both: [Spelled] = [
      .items(open: "[", items: [.text("9"), .text("2")], close: "]"), .text("y"),
    ]
    #expect(redrawer.changed(forms, forms) == .nothing)
    #expect(redrawer.changed(forms, first) == .item(draw: 0, way: [0]))
    #expect(redrawer.changed(forms, both) == .more)
  }

  /// Each part's fresh values come from a stream of its own, keyed on the run's seed and the
  /// part's place, its simplest first: the same in every edition.
  @Test func aPartsFreshValuesAreItsStreams() async throws {
    let seen = Given<[UInt8]>()
    let one = try await forAll(twoBytes).redrawer("0/255 7/255", redraws: 3) { xs in
      seen.tries.append(xs)
      #expect(xs[1] < 7)
    }
    seen.tries = []
    _ = await one.partsLeftOut()
    // The first byte's simplest and three fresh values, then the second's simplest, which passes.
    #expect(seen.tries.map { xs in xs[0] } == [0, 239, 255, 0, 0])
  }

  @Test func atMostFourRelationsAreCheckedKeepingThoseSaid() async throws {
    let four = forAll(
      integers(Int32.self).named("a"), integers(Int32.self).named("b"),
      integers(Int32.self).named("c"), integers(Int32.self).named("d"))
    let redrawer = try await four.redrawer(zeros(4), redraws: 2) { first, second, _, _ in
      #expect(first != second)
    }
    let draws = Related(
      values: redrawer.values(of: redrawer.choices), names: ["a", "b", "c", "d"],
      kept: [false, false, false, false])
    #expect(await redrawer.related(draws) == [nil, "a", nil, nil])
  }

  /// A relation's fresh values come from a stream keyed on the run's seed and the pair's places,
  /// its simplest first.
  @Test func aRelationsFreshValuesAreItsStreams() async throws {
    let seen = Given<Int32>()
    let three = forAll(
      integers(Int32.self).named("a"), integers(Int32.self).named("b"),
      integers(Int32.self).named("c"))
    let redrawer = try await three.redrawer(zeros(3), redraws: 2) { _, second, third in
      seen.tries.append(second)
      #expect(third != second)
    }
    let draws = Related(
      values: redrawer.values(of: redrawer.choices), names: ["a", "b", "c"],
      kept: [false, false, false])
    seen.tries = []
    #expect(await redrawer.related(draws) == [nil, nil, "b"])
    // b by a and c by a each pass at a's first fresh value, then c by b holds: b's simplest and
    // its two fresh values.
    #expect(seen.tries == [0, -32769, 0, 0, 0, -2_072_756_957, -100])
  }

  @Test func aRelationMostlyDiscardedIsNotSaid() async throws {
    let ab = forAll(integers(Int32.self).named("a"), integers(Int32.self).named("b"))
    let body = { (first: Int32, second: Int32) throws in
      try assume(first == 0)
      #expect(first != second)
    }
    let draws = Related(values: [Int32(0), Int32(0)], names: ["a", "b"], kept: [false, false])
    let three = try await ab.redrawer(zeros(2), redraws: 3, body)
    #expect(await three.related(draws) == [nil, nil])
    let one = try await ab.redrawer(zeros(2), redraws: 1, body)
    #expect(await one.related(draws) == [nil, "a"])
  }
}
