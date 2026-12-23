import Testing

@testable import Proptastic

/// The spans `domain` records drawing `text` as a property's only draw, on a shrinker's replay.
func spans<D: IntoDomain>(_ domain: D, _ text: String) throws -> String {
  let source = Source.spanned(try Choices(parsing: text).choices)
  _ = source.draw(domain, in: .draw)
  return source.typed.spans.text
}

/// The contract's steps: one that adds a number, and one that clears.
func addsAndClears() -> Steps<Int32> {
  steps { Int32(0) }
    .step("add", integers(Int32.self)) { sum, number in sum &+= number }
    .step("clear") { sum in sum = 0 }
}

/// What a check holds of a value: that it's even.
func isEven(_ number: Int32) -> Bool { number % 2 == 0 }

/// The contract's value told how many branches are left.
private func toldWhatIsLeft() -> Recursive<Int32> {
  recursive(1) { left, inner in
    domain { source in
      left == 0 ? source.draw(integers(Int32.self)) : source.draw(inner(left - 1))
    }
  }
}

@Suite struct SpanTests {
  /// The contract's examples a Swift test can't draw yet: none, every one is held.
  static let awaiting: [String] = []

  /// Each of the contract's domains as Swift writes it, `integers()` the 32-bit ones Java's are.
  static let domains: [String: @Sendable (String) throws -> String] = [
    "lists(integers())": { try spans(lists(integers(Int32.self)), $0) },
    "lists(integers()).ofSize(atLeast(1))": {
      try spans(lists(integers(Int32.self)).ofSize(atLeast: 1), $0)
    },
    "lists(lists(integers()))": { try spans(lists(lists(integers(Int32.self))), $0) },
    "sets(integers())": { try spans(sets(integers(Int32.self)), $0) },
    "optionals(integers())": { try spans(optionals(integers(Int32.self)), $0) },
    "integers().filter(even)": { try spans(integers(Int32.self).filter(isEven), $0) },
    "recursive(integers(), inner -> domain(inner, inner, sum))": {
      try spans(recursive(integers(Int32.self)) { inner in domain(inner, inner, into: &+) }, $0)
    },
    "recursive(1, (left, inner) -> left == 0 ? integers() : inner(left - 1))": {
      try spans(toldWhatIsLeft(), $0)
    },
    "steps(start).step(\"add\", integers(), add).step(\"clear\", clear)": {
      try spans(StepsDomain(steps: addsAndClears()), $0)
    },
    "maps(integers(), strings())": { try spans(maps(integers(Int32.self), strings()), $0) },
    "strings()": { try spans(strings(), $0) },
    "domain(integers(), strings(), constructor)": {
      try spans(domain(integers(Int32.self), strings()) { number, text in "\(number) \(text)" }, $0)
    },
    // `map` adds no span, so a number written as text draws as the number does.
    "oneOf(integers(), strings())": {
      try spans(oneOf(integers(Int32.self).map { number in "\(number)" }, strings()), $0)
    },
  ]

  @Test func eachDrawsTheContractsSpans() throws {
    let examples = try contractSection("counterexamples", "spans", "examples")
    var checked = 0
    for example in examples {
      let domain = try #require(example["domain"] as? String)
      if Self.awaiting.contains(domain) { continue }
      let draw = try #require(Self.domains[domain], "\(domain)")
      let choices = try #require(example["choices"] as? String)
      #expect(try draw(choices) == example["spans"] as? String, "\(domain) from \(choices)")
      checked += 1
    }
    #expect(checked == 15)
  }

  @Test func theLabelsAreTheContracts() throws {
    let labels = try contractSection("counterexamples", "spans", "labels")
    #expect(labels.map { $0["label"] as? String } == Label.allCases.map(\.rawValue))
  }

  @Test func spansNestAsTheyOpenedAndClosed() {
    var recorder = Recorder()
    let draw = recorder.open(.draw, from: 0)
    let list = recorder.open(.list, from: 0)
    recorder.close(recorder.open(.element, from: 0), at: 2)
    let second = recorder.open(.element, from: 2)
    recorder.close(second, at: 4)
    recorder.close(list, at: 5)
    recorder.close(draw, at: 5)
    let spans = recorder.spans(end: 5)
    #expect(spans.text == "draw[0,5){list[0,5){element[0,2) element[2,4)}}")
    #expect(spans.inside(list, [.element]) == [2, 3])
    #expect(spans.inside(nil, [.draw]) == [0])
    #expect(spans.inside(3, [.element]).isEmpty)
    #expect(spans.innermost(3, [.element, .list]) == 3)
    #expect(spans.innermost(4, [.element]) == nil)
    #expect(spans.length(3) == 2)
  }

  @Test func aSpanLeftOpenEndsPastTheLastChoiceAndClosingAnOuterOneClosesIt() {
    var recorder = Recorder()
    let record = recorder.open(.record, from: 0)
    _ = recorder.open(.field, from: 1)
    _ = recorder.open(.filter, from: 2)
    recorder.close(record, at: 3)
    let after = recorder.open(.optional, from: 3)
    _ = recorder.open(.element, from: 3)
    _ = after
    #expect(
      recorder.spans(end: 4).text
        == "record[0,3){field[1,3){filter[2,3)}} optional[3,4){element[3,4)}")
  }

  @Test func aMapsEntriesEachHaveASpanFromTheirFlag() throws {
    let digits = integers(UInt32.self).atMost(9)
    let text = try spans(maps(digits, digits), "1/1 3/9 4/9 1/1 5/9 6/9 0/1")
    #expect(text == "draw[0,7){map[0,7){entry[0,3) entry[3,6)}}")
  }

  @Test func onlyTheSpansStraightInsideAParentAreItsAndTheInnermostHoldsFromItsFirst() throws {
    let source = Source.spanned(try Choices(parsing: "1/1 1/1 7/9 0/1 1/1 0/1 0/1").choices)
    _ = source.draw(lists(lists(integers(UInt32.self).atMost(9))), in: .draw)
    let spans = source.typed.spans
    #expect(
      spans.text
        == "draw[0,7){list[0,7){element[0,4){list[1,4){element[1,3)}} element[4,6){list[5,6)}}}")
    #expect(spans.inside(0, [.list]) == [1])
    #expect(spans.inside(1, [.element]) == [2, 5])
    #expect(spans.inside(3, [.element]) == [4])
    #expect(spans.innermost(1, [.element]) == 4)
    #expect(spans.innermost(4, [.element]) == 5)
    #expect(spans.innermost(3, [.element]) == 2)
  }

  @Test func aRandomTryAndAPlainReplayKeepNoSpans() throws {
    let random = Source.random(7)
    _ = random.draw(lists(integers(Int32.self)), in: .draw)
    #expect(random.typed.spans.text.isEmpty)
    let replay = Source.replay(try Choices(parsing: "1/1 3/4294967295 0/1"))
    _ = replay.draw(lists(integers(Int32.self)), in: .draw)
    #expect(replay.typed.spans.text.isEmpty)
  }
}
