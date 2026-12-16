import Testing

@testable import Proptastic

/// The labels `marks` marked, each with whether it held, as `label:held`.
func held(_ marks: Marks) -> [String] {
  marks.marked.map { marked in "\(marked.label):\(marked.held)" }
}

/// `labels` counted as a run counts its tries: each label `counts` names, held that many times.
func counted(_ counts: [(String, Int)], asking asked: [(String, Double)] = []) -> Labels {
  let labels = Labels()
  let asking = Marks(asked: asked)
  for (label, _) in counts { asking.mark(label, false) }
  labels.marked(asking, counts: true)
  for (label, count) in counts {
    for _ in 0..<count {
      let marks = labels.marking()
      marks.mark(label, true)
      labels.marked(marks, counts: true)
    }
  }
  return labels
}

@Suite struct LabelsTests {
  @Test func aLabelHoldsIfItHeldAtAnyMarkInTheTry() {
    let marks = Marks(asked: [])
    Marks.$current.withValue(marks) {
      classify(false, "small")
      classify(true, "even")
      classify(true, "small")
      classify(false, "even")
      classify(false, "never")
    }
    #expect(held(marks) == ["small:true", "even:true", "never:false"])
  }

  @Test func outsideACountedTryNothingIsMarked() {
    let marks = Marks(asked: [])
    classify(true, "outside")
    require(10, true, "outside")
    #expect(marks.marked.isEmpty && marks.asked.isEmpty)
  }

  @Test func requireMarksItsLabelAndAsksItsShareOnce() {
    let marks = Marks(asked: [])
    Marks.$current.withValue(marks) {
      require(10, false, "full")
      require(10.0, true, "full")
      require(2.5, true, "rare")
    }
    #expect(held(marks) == ["full:true", "rare:true"])
    #expect(marks.asked.map(\.label) == ["full", "rare"])
    #expect(marks.asked.map(\.percent) == [10, 2.5])
  }

  @Test func aShareAskedByATryBeforeIsKeptForTheNext() {
    let labels = Labels()
    let first = labels.marking()
    #expect(first.ask(10, of: "full") == nil)
    labels.marked(first, counts: false)
    let second = labels.marking()
    #expect(second.ask(10, of: "full") == nil)
    #expect(second.ask(20, of: "full") == 10)
    #expect(labels.required.map(\.label) == ["full"])
    #expect(labels.isEmpty)
  }

  @Test func aPercentIsWrittenAsJavaAndRustWriteIt() {
    #expect(Marks.written(10) == "10")
    #expect(Marks.written(2.5) == "2.5")
    #expect(Marks.written(-1) == "-1")
    #expect(Marks.written(.nan) == "NaN")
    #expect(Marks.written(1e20) == "1e+20")
    #expect(Marks.written(1e18) == "1e+18")
    #expect(Marks.written(1e17) == "100000000000000000")
  }

  @Test func aTryThatDidntRunIsntCounted() {
    let labels = Labels()
    let marks = labels.marking()
    marks.mark("any", true)
    labels.marked(marks, counts: false)
    #expect(labels.isEmpty)
    #expect(labels.count("any") == 0)
  }

  @Test func aTrysLabelsAreCountedInTheOrderFirstUsed() {
    let labels = Labels()
    let first = labels.marking()
    first.mark("b", true)
    first.mark("a", false)
    labels.marked(first, counts: true)
    let second = labels.marking()
    for label in ["a", "c", "b"] { second.mark(label, true) }
    labels.marked(second, counts: true)
    #expect(labels.count("a") == 1)
    #expect(labels.count("b") == 2)
    #expect(labels.count("c") == 1)
    #expect(labels.count("never") == 0)
    #expect(!labels.isEmpty)
    #expect(labels.recorded.text == #"{"b":2,"a":1,"c":1}"#)
  }

  @Test func theTableAlignsItsLabelsAndDrawsABarForEachShare() {
    let labels = counted([("empty", 6), ("1 to 9", 71), ("none", 0)])
    #expect(
      labels.table(tries: 100) == """
          classify    tries
          empty           6    6.0%  █▎
          1 to 9         71   71.0%  ██████████████▎
          none            0    0.0%
        """)
  }

  @Test func aLongLabelWidensTheColumnAndACountHasItsThousandsGrouped() {
    let labels = counted([("a basket over the limit", 1_234)])
    #expect(
      labels.table(tries: 1_234) == """
          classify                   tries
          a basket over the limit    1,234  100.0%  ████████████████████
        """)
    #expect(
      counted([("x", 0)]).table(tries: 0) == "  classify    tries\n  x               0    0.0%")
  }

  @Test func aBarIsToTheNearestEighthOfACell() {
    #expect(bar(0) == "")
    #expect(bar(0.31) == "")
    #expect(bar(0.32) == "▏")
    #expect(bar(5) == "█")
    #expect(bar(6) == "█▎")
    #expect(bar(5 + 7 * 0.625) == "█▉")
    #expect(bar(100) == String(repeating: "█", count: 20))
  }

  @Test func aWidthIsCountedAsJavaCountsAString() {
    #expect(padded("classify", to: 12) == "classify    ")
    #expect(padded("longer than", to: 4) == "longer than ")
    #expect(padded("é", to: 3) == "é  ")
    #expect(padded("😀", to: 4) == "😀  ")
    #expect(rightAligned("71.0", 6) == "  71.0")
    #expect(rightAligned("1,234,567", 5) == "1,234,567")
    #expect("a b  ".trimmingTrailingSpaces == "a b")
  }

  @Test func aPasssHeaderSaysItsTriesAndAnyDiscarded() {
    #expect(Labels.passed("p()", tries: 100, discarded: 0) == "p() passed 100 tries")
    #expect(Labels.passed("p()", tries: 1, discarded: 0) == "p() passed 1 try")
    #expect(
      Labels.passed("p()", tries: 1_000, discarded: 4) == "p() passed 1,000 tries · 4 discarded")
  }
}
