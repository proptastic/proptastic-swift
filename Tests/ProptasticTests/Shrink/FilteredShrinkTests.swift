import Testing

@testable import Proptastic

/// A number that a filter keeps one in ten of.
private func tens() -> Filter<Integers<Int32>> { integers(Int32.self).filter { $0 % 10 == 0 } }

/// The sum of `numbers`, which doesn't overflow.
private func sum(_ numbers: [Int32]) -> Int64 {
  numbers.reduce(0) { sum, number in sum + Int64(number) }
}

/// The first of 1,000 tries from `seed` whose value of `domain` fails, replayed keeping each
/// draw's span, as a run starts a shrink; nil if none fails, as a filter may give up every time.
private func firstFailing<D: IntoDomain>(
  _ domain: D, seed: UInt64, _ fails: (D.Value) -> Bool
) -> Typed? {
  for each in 0..<UInt64(1_000) {
    let source = Source.random(seed &* 1_000 &+ each)
    let value = source.draw(domain)
    if source.rejected == nil, fails(value) {
      let spanned = Source.spanned(source.drawn)
      _ = spanned.draw(domain)
      return spanned.typed
    }
  }
  return nil
}

/// What a candidate of `domain` drew, failing where `fails` says and no filter rejected it.
private func ran<D: IntoDomain>(_ domain: D, _ candidate: [Choice], _ fails: (D.Value) -> Bool)
  -> ShrinkTest.Ran
{
  let source = Source.spanned(candidate)
  let value = source.draw(domain)
  return source.rejected == nil && fails(value) ? .failed(source.typed) : .passed(source.drew)
}

/// A shrink followed: every candidate it ran, and what it came to.
private struct Followed {
  let candidates: [String]
  let shrunk: Shrunk

  /// As Java's `ShrinkerTest` sums a shrink up, the candidates hashed as the contract's are.
  var summary: String {
    let found = Choices(shrunk.choices.choices).description
    let hex = String(fnv1a(candidates.joined(separator: ";")), radix: 16)
    let hash = String(repeating: "0", count: 16 - hex.count) + hex
    return "\(candidates.count) runs, \(shrunk.steps) steps, \(found), \(hash)"
  }
}

/// The shrink of `start`, drawn by `domain`, where `fails`: by a test that says what a passing
/// candidate drew where `seeing`, else by one that says only which failed.
private func followed<D: IntoDomain>(
  _ domain: D, _ start: Typed, seeing: Bool = true, budget: Int = shrinkBudget,
  _ fails: @escaping (D.Value) -> Bool
) async -> Followed {
  let candidates = Candidates()
  let test = ShrinkTest { candidate in
    candidates.written.append(Choices(candidate).description)
    let drawn = ran(domain, candidate, fails)
    return seeing || drawn.failed ? drawn : .passed(nil)
  }
  let shrunk = await shrink(start, budget: budget, seeing: test)
  return Followed(candidates: candidates.written, shrunk: shrunk)
}

/// What `domain` draws from `choices`.
private func value<D: IntoDomain>(_ domain: D, _ choices: Typed) -> D.Value {
  Source.replay(choices.choices).draw(domain)
}

/// `text`'s choices, drawn by `domain` keeping each draw's span: a start Java's `ShrinkerTest`
/// found, so a pinned shrink from it is the Java edition's too.
private func started<D: IntoDomain>(_ domain: D, _ text: String) throws -> Typed {
  let source = Source.spanned(try Choices(parsing: text).choices)
  _ = source.draw(domain)
  return source.typed
}

/// A failure under a filter shrinks to the least value the filter keeps (decision 183).
@Suite struct FilteredShrinkTests {
  /// A number under a filter that keeps one in ten shrinks to the least value it keeps that
  /// fails, from every seed, alone or in a list: the values between those it keeps read as passes
  /// to a binary search, so a search draws the filter's attempt again after each candidate.
  @Test func aStrictlyFilteredNumberShrinksToTheLeastItKeeps() async throws {
    let over100 = { (number: Int32) in number > 100 }
    let overInAList = { (numbers: [Int32]) in sum(numbers) > 100 }
    for seed in UInt64(1)...100 {
      let alone = try #require(firstFailing(tens(), seed: seed, over100))
      let shrunk = await followed(tens(), alone, over100).shrunk
      #expect(value(tens(), shrunk.choices) == 110, "seed \(seed)")
      let listed = try #require(firstFailing(lists(tens()), seed: seed, overInAList))
      let shrunkList = await followed(lists(tens()), listed, overInAList).shrunk
      #expect(value(lists(tens()), shrunkList.choices) == [110], "seed \(seed)")
    }
  }

  /// A test that says only whether a candidate failed, not what it drew when it passed, still
  /// shrinks a strictly filtered number to the least it keeps.
  @Test func aStrictlyFilteredNumberShrinksWhereOnlyFailuresAreSeen() async throws {
    let over100 = { (number: Int32) in number > 100 }
    for seed in UInt64(1)...20 {
      let start = try #require(firstFailing(tens(), seed: seed, over100))
      let shrunk = await shrink(start) { candidate in
        let drawn = ran(tens(), candidate, over100)
        return drawn.failed ? drawn.drawn : nil
      }
      #expect(value(tens(), shrunk.choices) == 110, "seed \(seed)")
    }
  }

  /// A filter that keeps fewer than one value in a hundred can still stop short: a filter draws
  /// 100 times before it gives up, so the attempts ahead of a candidate may hold none it keeps.
  @Test func aFilterThatKeepsFewerThanOneInAHundredCanStopShort() async {
    let thousands = integers(Int32.self).filter { $0 % 1_000 == 0 }
    let over5000 = { (number: Int32) in number > 5_000 }
    var stopped: [Int32] = []
    for seed in UInt64(1)...10 {
      if let start = firstFailing(thousands, seed: seed, over5000) {
        let shrunk = await followed(thousands, start, over5000).shrunk
        stopped.append(value(thousands, shrunk.choices))
      }
    }
    #expect(!stopped.isEmpty)
    #expect(stopped.contains { number in number > 10_000 })
  }

  /// Every candidate a strict filter's shrink runs from Java's starts, where the test says what a
  /// passing candidate drew and where it doesn't, alone and in a list: the Java edition's own
  /// summaries, so each of decision 183's candidates is held to it.
  @Test func aStrictFiltersShrinkRunsJavasCandidates() async throws {
    let alone = try started(tens(), firstOfSeedOne)
    let over100 = { (number: Int32) in number > 100 }
    let aloneRuns = "251 runs, 27 steps, 219/4294967295, 5d60ac314e7ae5cc"
    #expect(await followed(tens(), alone, over100).summary == aloneRuns)
    #expect(await followed(tens(), alone, seeing: false, over100).summary == aloneRuns)
    let listed = try started(lists(tens()), listOfTensFromJava)
    let overInAList = { (numbers: [Int32]) in sum(numbers) > 100 }
    let seeing = await followed(lists(tens()), listed, overInAList).summary
    #expect(seeing == "355 runs, 51 steps, 1/1 219/4294967295 0/1, dcdf65277e60c5b1")
    let failingOnly = await followed(lists(tens()), listed, seeing: false, overInAList).summary
    #expect(failingOnly == "354 runs, 51 steps, 1/1 219/4294967295 0/1, c5669b1440d2a5f1")
  }

  /// Every candidate the shrinks of other filters run from Java's starts: one that keeps one in
  /// two, one that keeps one in seven, a filtered number after a plain one in a record and before
  /// one, and a list of even numbers.
  @Test(arguments: javasOtherFilters)
  func otherFiltersShrinksRunJavasCandidates(java: JavaShrink) async throws {
    let shrink = try #require(otherFilters[java.scenario])
    let shrunk = try await shrink(java.start)
    #expect(shrunk == java.summary)
  }

  /// An attempt whose span runs past the choices is lowered as far as they go: its one choice
  /// searched with the attempts ahead, and no place past the last read.
  @Test func anAttemptPastTheChoicesIsLoweredAsFarAsTheyGo() async {
    let start = spanned(.attempt, 3, under(1_000, [4]))
    #expect(await ran(start) { await $0.lowerFilteredEach() } == [[2, 3], [3]])
  }

  /// A strict filter's shrink within a budget runs the first candidates of the whole shrink and
  /// no more.
  @Test func aStrictFiltersShrinkKeepsToItsBudget() async throws {
    let start = try started(lists(tens()), "1/1 3/4294967295 3199178379/4294967295 0/1")
    let overInAList = { (numbers: [Int32]) in sum(numbers) > 100 }
    let whole = await followed(lists(tens()), start, overInAList)
    #expect(whole.summary == "215 runs, 27 steps, 1/1 219/4294967295 0/1, e458eae389d027cc")
    let count = whole.candidates.count
    let budgets: [Int] = Array(0...12) + Array(stride(from: 13, to: count, by: 9)) + [count + 1]
    for budget in budgets {
      let within = await followed(lists(tens()), start, budget: budget, overInAList)
      #expect(within.candidates == Array(whole.candidates.prefix(budget)), "within \(budget)")
    }
  }

  /// A property under a strict filter reports the least value the filter keeps that fails, its
  /// test saying what each candidate drew, so a candidate that passed is run again only where the
  /// filter kept a value ahead of the lowered one and something read past it.
  @Test func aPropertyUnderAStrictFilterReportsTheLeastItKeeps() async {
    let checked = Seen()
    let atMost100: ([Int32]) throws -> Void = { numbers in
      checked.add("\(numbers)")
      try #require(sum(numbers) <= 100)
    }
    let issues = await reported { reporting in
      await forAll(lists(tens())).seed(1).check(reporting: reporting, atMost100)
    }
    #expect(issues.count == 1)
    #expect(issues.first?.contains("shrunk counterexample: [110]\n") == true)
    // 238 to shrink it, the last with two places changed at once (decisions 202 and 203), and say
    // what mattered, and one more to find its one element did, tried at its simplest (decision 192).
    #expect(checked.all.count == 239)
  }
}

/// The first failing value of seed 1 of a ten over 100, in Java's `ShrinkerTest`.
private let firstOfSeedOne = """
  4294967293/4294967295 206/4294967295 4294967293/4294967295 131069/4294967295 1/4294967295 \
  2337985479/4294967295
  """

/// The first failing value of seed 1 of a list of tens summing over 100, in Java's
/// `ShrinkerTest`: where a test that says what a passing candidate drew runs one more.
private let listOfTensFromJava = """
  1/1 66/4294967295 2581130121/4294967295 70/4294967295 3679915537/4294967295 \
  4294967293/4294967295 131/4294967295 1263045310/4294967295 1243477922/4294967295 3/4294967295 \
  80/4294967295 1/1 3785753151/4294967295 949222396/4294967295 1/4294967295 \
  2888623457/4294967295 1070054706/4294967295 2487303696/4294967295 2/4294967295 2/4294967295 \
  511/4294967295 3/4294967295 2915883158/4294967295 1830701112/4294967295 86/4294967295 \
  2903907588/4294967295 1/4294967295 75/4294967295 3/4294967295 4294967295/4294967295 \
  255/4294967295 253/4294967295 3/4294967295 1/4294967295 92/4294967295 133/4294967295 \
  2065698965/4294967295 1296769300/4294967295 1/1 1/4294967295 0/4294967295 1/1 159/4294967295 \
  1/1 1/4294967295 256/4294967295 3508847090/4294967295 2/4294967295 4294967293/4294967295 \
  1791318709/4294967295 131071/4294967295 19/4294967295 1/1 10/4294967295 4218175288/4294967295 \
  3898909947/4294967295 237/4294967295 382764246/4294967295 3/4294967295 4294967293/4294967295 \
  793426341/4294967295 798497092/4294967295 3029971287/4294967295 2875415489/4294967295 \
  587104716/4294967295 1/4294967295 0/4294967295 1/1 178/4294967295 4294967293/4294967295 \
  2685475753/4294967295 0/4294967295 1/1 3/4294967295 85/4294967295 163/4294967295 \
  160707845/4294967295 1788896786/4294967295 4294967293/4294967295 1491084673/4294967295 \
  252/4294967295 148/4294967295 1737730081/4294967295 3580383149/4294967295 \
  4294967293/4294967295 255/4294967295 2/4294967295 208/4294967295 166/4294967295 3/4294967295 \
  3/4294967295 2717233540/4294967295 1/1 1390159496/4294967295 4014665899/4294967295 1/1 \
  253/4294967295 227/4294967295 163/4294967295 143/4294967295 49/4294967295 245/4294967295 \
  3/4294967295 189/4294967295 2645937702/4294967295 3976962319/4294967295 1/1 0/4294967295 1/1 \
  3/4294967295 1/4294967295 4294967293/4294967295 118/4294967295 197/4294967295 89/4294967295 \
  2558753119/4294967295 1/1 245/4294967295 4294967293/4294967295 1171876711/4294967295 \
  4294967295/4294967295 0/4294967295 1/1 0/4294967295 1/1 1/4294967295 2/4294967295 \
  4294967295/4294967295 2675553011/4294967295 3027758169/4294967295 1006925928/4294967295 \
  3815712870/4294967295 3/4294967295 2/4294967295 972695501/4294967295 3837560537/4294967295 \
  2/4294967295 3749515652/4294967295 25/4294967295 111/4294967295 0/4294967295 0/1
  """

/// The shrinks of `otherFiltersShrinksRunJavasCandidates`, by scenario, each from a start to its
/// summary.
private let otherFilters: [String: @Sendable (String) async throws -> String] = [
  "evens": evens, "sevens": sevens, "pairs": pairs, "even items": evenItems,
  "tens first": tensFirst,
]

/// A number a filter keeps one in two of over 100, from `start`.
@Sendable private func evens(_ start: String) async throws -> String {
  let evens = integers(Int32.self).filter { $0 % 2 == 0 }
  let over100 = { (number: Int32) in number > 100 }
  return await followed(evens, try started(evens, start), over100).summary
}

/// A number a filter keeps one in seven of over 50, from `start`.
@Sendable private func sevens(_ start: String) async throws -> String {
  let sevens = integers(Int32.self).filter { $0 % 7 == 3 }
  let over50 = { (number: Int32) in number > 50 }
  return await followed(sevens, try started(sevens, start), over50).summary
}

/// A number over 5, then a ten over 100, from `start`.
@Sendable private func pairs(_ start: String) async throws -> String {
  let pairs = tupled(integers(Int32.self), tens())
  let fails = { (pair: (Int32, Int32)) in pair.0 > 5 && pair.1 > 100 }
  return await followed(pairs, try started(pairs, start), fails).summary
}

/// A ten over 100, then a number over 5, from `start`.
@Sendable private func tensFirst(_ start: String) async throws -> String {
  let pairs = tupled(tens(), integers(Int32.self))
  let fails = { (pair: (Int32, Int32)) in pair.0 > 100 && pair.1 > 5 }
  return await followed(pairs, try started(pairs, start), fails).summary
}

/// A list of even numbers up to 1,000 summing over 1,100, from `start`.
@Sendable private func evenItems(_ start: String) async throws -> String {
  let evenItems = lists(integers(Int32.self).atLeast(0).atMost(1_000).filter { $0 % 2 == 0 })
  let over1100 = { (numbers: [Int32]) in sum(numbers) > 1_100 }
  return await followed(evenItems, try started(evenItems, start), over1100).summary
}

/// A shrink Java's `ShrinkerTest` ran: its scenario, its start and what it came to.
struct JavaShrink: Sendable, CustomTestStringConvertible {
  let scenario: String
  let start: String
  let summary: String

  init(_ scenario: String, _ start: String, _ summary: String) {
    self.scenario = scenario
    self.start = start
    self.summary = summary
  }

  var testDescription: String { "\(scenario) from \(start)" }
}

/// Java's `ShrinkerTest.otherFiltersShrinksRunTheseCandidates`, seeds 1 to 3: each scenario's
/// start and what its shrink came to, the candidates hashed as the contract's are.
private let javasOtherFilters: [JavaShrink] = [
  JavaShrink(
    "evens", "2967633095/4294967295", "213 runs, 29 steps, 203/4294967295, 00776c7aae4d1494"),
  JavaShrink(
    "sevens", "2967633095/4294967295 1520773371/4294967295",
    "198 runs, 11 steps, 103/4294967295, eb26f3d5387df7fa"
  ),
  JavaShrink(
    "pairs", firstOfSeedOne, "345 runs, 85 steps, 11/4294967295 219/4294967295, 276d9a2a9e5b5810"),
  JavaShrink(
    "even items", "1/1 66/1000 1/1 2/1000 1/1 145/1000 1000/1000 1/1 131/1000 1000/1000 0/1",
    "271 runs, 17 steps, 1/1 102/1000 1/1 1000/1000 0/1, 289d965912456988"
  ),
  JavaShrink(
    "tens first", firstOfSeedOne + " 91/4294967295",
    "462 runs, 36 steps, 219/4294967295 11/4294967295, 6987d7ff535d3281"
  ),
  JavaShrink(
    "evens", "311734999/4294967295", "177 runs, 19 steps, 203/4294967295, a452a12db438b2ff"),
  JavaShrink(
    "even items",
    "1/1 295/1000 0/1000 1/1 0/1000 1/1 394/1000 1/1 780/1000 1/1 219/1000 110/1000 1/1 462/1000 0/1",
    "289 runs, 11 steps, 1/1 102/1000 1/1 1000/1000 0/1, 2632a92e2c823217"
  ),
  JavaShrink(
    "evens", "1974349151/4294967295", "202 runs, 28 steps, 203/4294967295, badfdd13b1a59c6c"),
  JavaShrink(
    "sevens", "1974349151/4294967295", "148 runs, 6 steps, 103/4294967295, 36115d3088cc763b"),
  JavaShrink(
    "pairs", pairsOfSeedThree,
    "349 runs, 92 steps, 11/4294967295 219/4294967295, 2888a33206369690"
  ),
  JavaShrink(
    "even items", evenItemsOfSeedThree,
    "259 runs, 5 steps, 1/1 102/1000 1/1 1000/1000 0/1, 15a87dae0b387869"
  ),
  JavaShrink(
    "tens first",
    "3706565982/4294967295 1/4294967295 2/4294967295 1555653959/4294967295 4294967293/4294967295",
    "381 runs, 81 steps, 219/4294967295 11/4294967295, 210c9d79e14d88ee"
  ),
]

/// The first failing pair of seed 3, in Java's `ShrinkerTest`.
private let pairsOfSeedThree = """
  4294967293/4294967295 4294967293/4294967295 4217499228/4294967295 720608406/4294967295 \
  4294967293/4294967295 4294967295/4294967295 2/4294967295 152/4294967295 481201679/4294967295
  """

/// The first failing list of even items of seed 3, in Java's `ShrinkerTest`.
private let evenItemsOfSeedThree = """
  1/1 794/1000 1/1 166/1000 1/1 1/1000 0/1000 1/1 247/1000 222/1000 1/1 256/1000 1/1 3/1000 \
  640/1000 1/1 1000/1000 1/1 917/1000 910/1000 0/1
  """
