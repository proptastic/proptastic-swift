import Testing

@testable import Proptastic

/// The magic bytes the planted bug waits behind, each compared in turn, as a header reader does.
let magic: [UInt8] = [0xCA, 0xFE, 0xBA, 0xBE]

/// A header reader with a bug behind its magic bytes, its branches and comparisons made by hand
/// as an instrumented build makes them: each byte matched takes the search one edge further.
func readHeader(_ bytes: [UInt8], _ probes: FakeProbes) throws {
  probes.hit(0)
  for (place, expected) in magic.enumerated() {
    guard place < bytes.count else { return probes.hit(9) }
    probes.compared(UInt64(expected), UInt64(bytes[place]))
    guard bytes[place] == expected else { return probes.hit(10 + place) }
    probes.hit(1 + place)
  }
  throw Planted(description: "a header of \(bytes.count) bytes")
}

/// What the 400 inputs of `theSearchsStreamIsPinnedByItsSeed` were: their bytes, their sum, and
/// how many started with the first magic byte. The Rust edition's search pins the same three.
let pinned = [3_271, 252_223, 53]

/// What the 400 inputs of `aSearchWithNothingComparedDrawsItsChangesAlone` were, as the Rust
/// edition's search pins them.
let uncompared = [4_646, 374_990, 0]

@Suite struct SearchTests {
  @Test func aGuidedSearchFindsABugBehindFourComparedBytes() async throws {
    let probes = FakeProbes()
    let ended = try await searched(plan(probes, seed: 0x5eed, tries: 20_000)) { bytes in
      try readHeader(bytes, probes)
    }
    let failed = try #require(ended.failed)
    #expect(failed.fault.message.hasPrefix("a header of"))
    let drawn = Source.replay(failed.choices).draw(lists(integers(UInt8.self)))
    #expect(Array(drawn.prefix(4)) == magic)
    #expect(ended.progress.tries < 5_000)
    #expect(ended.progress.tries == ended.progress.valid + 1)
    #expect(probes.armed == false)
  }

  @Test func anInputIsKeptWhenItReachesAFeatureNoneBeforeItDid() async throws {
    let probes = FakeProbes()
    let three = "1/1 5/255 1/1 6/255 1/1 7/255 0/1"
    let ended = try await searched(plan(probes, tries: 200), from: ["0/1", "0/1", three]) { bytes in
      probes.hit(0)
      // An edge for each byte up to three, and another for three.
      for _ in 0..<min(bytes.count, 3) { probes.hit(1) }
      if bytes.count == 3 { probes.hit(2) }
    }
    #expect(ended.failed == nil)
    #expect(ended.kept.prefix(2).map(\.text) == ["0/1", three])
    #expect(ended.reached.prefix(2) == [1, 2])
    #expect(ended.reached.count == ended.kept.count)
    let progress = ended.progress
    #expect(progress.counts == [200, 200, ended.kept.count, ended.reached.reduce(0, +), 3, 60])
    #expect(probes.resets == 200)
  }

  @Test func eachInputIsNumberedInTheSearchFromOneTheKeptOnesFirst() async throws {
    let probes = FakeProbes()
    var search = Search(plan(probes, tries: 5))
    var numbers: [Int] = []
    _ = await search.run(from: [try choices("1/9"), try choices("2/9")]) { _, _, number in
      numbers.append(number)
      return .passed
    }
    #expect(numbers == [1, 2, 3, 4, 5])
  }

  @Test func aRejectedInputIsKeptForWhatItReachedButIsntValid() async throws {
    let probes = FakeProbes()
    var search = Search(plan(probes, tries: 50))
    let ended = await search.run(from: []) { source, _, _ in
      probes.hit(0)
      _ = source.draw(integers(UInt8.self).filter { $0 > 200 })
      return source.rejected.map { Ending.discarded(by: $0) } ?? .passed
    }
    #expect(ended.progress.tries == 50)
    #expect(ended.progress.valid < 50)
    #expect(ended.kept.count == 1)
  }

  @Test func theComparisonsADiscardedCheckMadeAreKeptAndDisarmed() async throws {
    let probes = FakeProbes()
    let ended = try await searched(plan(probes, seed: 0x5eed, tries: 3_000)) { bytes in
      probes.hit(0)
      for (place, expected) in [UInt8(0xC7), 0x3A].enumerated() {
        let byte = place < bytes.count ? bytes[place] : 0
        probes.compared(UInt64(expected), UInt64(byte))
        try assume(byte == expected)
        probes.hit(1 + place)
      }
      throw Planted(description: "both bytes")
    }
    #expect(ended.failed?.fault.message == "both bytes")
    #expect(ended.progress.valid == 0)
    #expect(probes.armed == false)
  }

  @Test func theInputsBeforeRunFirstAndOneThatFailsEndsTheSearch() async throws {
    let probes = FakeProbes()
    let seeds = ["0/1", "1/1 7/255 0/1"]
    let ended = try await searched(plan(probes, tries: 1_000), from: seeds) { bytes in
      if !bytes.isEmpty { throw Planted(description: "seven") }
    }
    let failed = try #require(ended.failed)
    #expect(failed.choices.text == "1/1 7/255 0/1")
    #expect(failed.fault.message == "seven")
    #expect(ended.progress.tries == 2 && ended.progress.valid == 1)
  }

  @Test func whatWasKeptBeforeCountsTowardTheTries() async throws {
    var seen: [[UInt8]] = []
    let seeds = ["0/1", "1/1 7/255 0/1", "1/1 9/255 0/1"]
    let ended = try await searched(plan(FakeProbes(), tries: 2), from: seeds) { seen.append($0) }
    #expect(ended.failed == nil && ended.progress.tries == 2)
    #expect(seen == [[], [7]])
  }

  @Test func aStoppedSearchStillRunsWhatWasKeptBefore() async throws {
    var stopped = plan(FakeProbes(), tries: 1_000)
    stopped.stopping = { true }
    let ended = try await searched(stopped, from: ["0/1"]) { _ in }
    #expect(ended.progress.tries == 1)
  }

  @Test func theSameSeedSearchesTheSameInputs() async throws {
    func tried(from seed: UInt64) async throws -> [[UInt8]] {
      let probes = FakeProbes()
      var seen: [[UInt8]] = []
      _ = try await searched(plan(probes, seed: seed, tries: 300)) { bytes in
        probes.hit(min(bytes.count, 63))
        seen.append(bytes)
      }
      return seen
    }
    let first = try await tried(from: 9)
    #expect(first.count == 300)
    #expect(try await tried(from: 9) == first)
    #expect(try await tried(from: 10) != first)
  }

  @Test func onceAnInputIsKeptTheSearchChangesItButOneInSixteenIsFresh() async throws {
    let probes = FakeProbes()
    var seen: [[UInt8]] = []
    _ = try await searched(plan(probes, tries: 64), from: ["1/1 7/255 1/1 7/255 0/1"]) { bytes in
      if seen.isEmpty { probes.hit(0) }
      seen.append(bytes)
    }
    // The input before is try 0; the search's own start at try 1, fresh at 16, 32 and 48.
    for fresh in [16, 32, 48] {
      #expect(!seen[fresh].contains(7), "\(fresh): \(seen[fresh])")
    }
    #expect(seen.dropFirst().count { $0.contains(7) } > 40)
  }

  /// The inputs a search of `tries` from `seed` ran, each checked by `check` after `probes` count
  /// its length.
  func inputs(
    seed: UInt64, tries: Int, _ probes: FakeProbes, _ check: @escaping ([UInt8]) throws -> Void
  ) async throws -> [[UInt8]] {
    var seen: [[UInt8]] = []
    _ = try await searched(plan(probes, seed: seed, tries: tries)) { bytes in
      seen.append(bytes)
      probes.hit(20 + min(bytes.count, 30))
      try check(bytes)
    }
    return seen
  }

  /// What the inputs were: how many bytes, their sum, and how many started with the first magic
  /// byte.
  func summed(_ inputs: [[UInt8]]) -> [Int] {
    let bytes = inputs.joined()
    return [bytes.count, bytes.reduce(0) { $0 + Int($1) }, inputs.count { $0.first == 0xCA }]
  }

  @Test func theSearchsStreamIsPinnedByItsSeed() async throws {
    let probes = FakeProbes()
    let seen = try await inputs(seed: 0x5eed, tries: 400, probes) { bytes in
      try? readHeader(bytes, probes)
    }
    #expect(summed(seen) == pinned)
  }

  @Test func aSearchWithNothingComparedDrawsItsChangesAlone() async throws {
    let probes = FakeProbes()
    var seen: [[UInt8]] = []
    _ = try await searched(plan(probes, seed: 0x5eed, tries: 400)) { bytes in
      probes.hit(min(bytes.count, 63))
      seen.append(bytes)
    }
    #expect(summed(seen) == uncompared)
  }

  @Test func itRunsUntilItsTimeIsUpAndSaysHowItsGoingEachSecond() async throws {
    var now = Duration.seconds(10)
    var said: [Search.Progress] = []
    var timed = plan(FakeProbes(), tries: nil)
    timed.budget = .seconds(3)
    timed.elapsed = { now }
    timed.progress = { said.append($0) }
    // Each try takes half a second.
    let ended = try await searched(timed) { _ in now += .milliseconds(500) }
    #expect(ended.failed == nil)
    #expect(ended.progress.tries == 6)
    #expect(said.map(\.tries) == [2, 4, 6])
  }

  @Test func aSearchWithNoLimitStopsWhenToldTo() async throws {
    var calls = 0
    var told = plan(FakeProbes(), tries: nil)
    told.stopping = {
      calls += 1
      return calls > 5
    }
    let ended = try await searched(told) { _ in }
    #expect(ended.progress.tries == 5)
  }

  @Test func theClockMeasuresFromWhenItsMade() {
    let elapsed = Search.clock()
    #expect(elapsed() >= .zero && elapsed() < .seconds(60))
  }
}
