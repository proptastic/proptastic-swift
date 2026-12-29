import Testing

@testable import Proptastic

/// How often a value was written out.
private final class TimesTold: @unchecked Sendable {
  @TaskLocal static var told: TimesTold?
  var times = 0
}

/// A number that tells each time it's written out.
private struct Told: CustomDebugStringConvertible {
  let number: Int
  var debugDescription: String {
    TimesTold.told?.times += 1
    return "told \(number)"
  }
}

/// An object a step changes.
private final class Box: CustomDebugStringConvertible {
  var number: Int
  init(_ number: Int) { self.number = number }
  var debugDescription: String { "a box of \(number)" }
}

/// A run's steps, written out only where a failure shows them.
@Suite struct SettledTests {
  @Test func numbersTextAndCollectionsOfThoseStayAsDrawn() {
    #expect(isSettled(Int.self) && isSettled((Int, Bool).self) && isSettled(Told.self))
    #expect(isSettled(String.self) && isSettled(Character.self))
    #expect(isSettled([String?].self) && isSettled(Set<Int>.self))
    #expect(isSettled([String: [Double]].self))
  }

  @Test func whatMayHoldAnObjectMayNot() {
    #expect(!isSettled(Box.self) && !isSettled((Int, Box).self) && !isSettled((() -> Int).self))
    #expect(!isSettled(Box?.self) && !isSettled([Box].self))
    #expect(!isSettled([Int: Box].self) && !isSettled([ObjectKey: Int].self))
    #expect(!isSettled(Set<ObjectKey>.self) && !isSettled(Any.self))
  }

  @Test func aPassingRunWritesNoneOfItsStepsOut() async {
    let written = TimesTold()
    await TimesTold.$told.withValue(written) {
      let adds = steps { 0 }.step("add", integers(Int.self).map(Told.init)) { _, _ in }
      let issues = Seen()
      await forAll(adds).check(reporting: Reporting(say: issues.add, tell: { _ in }), launch: [:])
      #expect(issues.all == [])
    }
    #expect(written.times == 0)
  }

  @Test func aStepThatChangesWhatItsGivenIsShownAsDrawn() async {
    let boxes = integers(Int.self).atLeast(0).atMost(9).map(Box.init)
    let empties = steps { 0 }.step("empty", boxes) { taken, box in
      box.number = -1
      taken += 1
      if taken == 2 { throw Full() }
    }
    let said = await failure(of: empties)
    #expect(said.contains("1. empty(a box of 0)") && !said.contains("a box of -1"), "\(said)")
    // Beside a flag, which stays as drawn.
    let fills = steps { 0 }.step("fill", boxes, booleans()) { taken, box, _ in
      box.number = -1
      taken += 1
      if taken == 2 { throw Full() }
    }
    let beside = await failure(of: fills)
    #expect(beside.contains("1. fill(a box of 0, false)"), "\(beside)")
    #expect(!beside.contains("a box of -1"), "\(beside)")
  }

  private func failure(of steps: Steps<Int>) async -> String {
    let issues = Seen()
    await forAll(steps).check(reporting: Reporting(say: issues.add), launch: [:])
    return issues.all.first ?? "it passed"
  }
}

private struct Full: Error {}

private final class ObjectKey: Hashable {
  static func == (one: ObjectKey, other: ObjectKey) -> Bool { one === other }
  func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
