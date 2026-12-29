import Proptastic
import Testing

/// One property timed: whether it fails, and whether it's timed only with `--slow`.
struct Scenario: Sendable {
  let name: String
  var fails = false
  var slow = false
  let check: @Sendable () async -> Void
}

/// The seed every scenario draws from, so two runs time the same work.
let seed: UInt64 = 0x5eed

/// What's timed: the same properties, by the same names, in every edition of proptastic. Those
/// that fail are timed to the end of shrinking and the report.
let scenarios: [Scenario] = [
  Scenario(name: "integer", check: integer),
  Scenario(name: "integers", check: fourIntegers),
  Scenario(name: "list", check: list),
  Scenario(name: "string", check: string),
  Scenario(name: "strings", check: listOfStrings),
  Scenario(name: "pattern", check: pattern),
  Scenario(name: "map", check: mapped),
  Scenario(name: "filter", check: filtered),
  Scenario(name: "assume", check: assumed),
  Scenario(name: "steps") { await counter("steps", "never below 0") { total in total >= 0 } },
  Scenario(name: "every-state") { await shop(5) },
  Scenario(name: "suite", check: suite),
  Scenario(name: "shrink-integer", fails: true, check: shrinkInteger),
  Scenario(name: "shrink-list", fails: true, check: shrinkList),
  Scenario(name: "shrink-string", fails: true, check: shrinkString),
  Scenario(name: "shrink-steps", fails: true) {
    await counter("shrink-steps", "under 20") { total in total < 20 }
  },
  Scenario(name: "every-state-100", slow: true) { await shop(100) },
]

/// What a check that doesn't hold throws: thrown rather than `#expect`ed, so a check's own cost
/// isn't Swift Testing's.
struct DoesNotHold: Error {}

func holds(_ held: Bool) throws {
  if !held { throw DoesNotHold() }
}

/// As many properties as a large project has, one try each: what each costs besides its tries.
@Sendable func suite() async {
  for index in 0..<300 {
    await forAll(integers()).id("suite-\(index)").seed(seed).tries(1)
      .check { number in try holds(number == number + 0) }
  }
}

@Sendable func integer() async {
  await forAll(integers()).id("integer").seed(seed).check { number in
    try holds(number == number + 0)
  }
}

@Sendable func fourIntegers() async {
  await forAll(integers(), integers(), integers(), integers()).id("integers").seed(seed)
    .check { one, two, three, four in
      let (all, reversed): (Int, Int) = (one ^ two ^ three ^ four, four ^ three ^ two ^ one)
      try holds(all == reversed)
    }
}

@Sendable func list() async {
  await forAll(lists(integers())).id("list").seed(seed)
    .check { list in try holds(list.sorted().count == list.count) }
}

@Sendable func string() async {
  await forAll(strings()).id("string").seed(seed)
    .check { text in try holds(text.unicodeScalars.count <= text.utf8.count) }
}

@Sendable func listOfStrings() async {
  await forAll(lists(strings())).id("strings").seed(seed)
    .check { texts in
      let length = texts.joined().utf8.count
      try holds(texts.allSatisfy { $0.utf8.count <= length })
    }
}

@Sendable func pattern() async {
  await forAll(strings().matching(#"[a-z]{1,8}@[a-z]{1,8}\.(com|org)"#)).id("pattern").seed(seed)
    .check { address in try holds(address.contains("@")) }
}

@Sendable func mapped() async {
  await forAll(integers().map { number in [number, number] }).id("map").seed(seed)
    .check { pair in try holds(pair.count == 2) }
}

@Sendable func filtered() async {
  await forAll(integers().filter { number in number % 2 == 0 }).id("filter").seed(seed)
    .check { number in try holds(number % 2 == 0) }
}

@Sendable func assumed() async {
  await forAll(integers()).id("assume").seed(seed)
    .check { number in
      try assume(number % 2 == 0)
      try holds(number % 2 == 0)
    }
}

@Sendable func shrinkInteger() async {
  await forAll(integers()).id("shrink-integer").seed(seed).check { number in
    try holds(number < 1_000)
  }
}

@Sendable func shrinkList() async {
  await forAll(lists(integers())).id("shrink-list").seed(seed)
    .check { list in try holds(list.reduce(0) { total, number in total &+ number } < 1_000) }
}

@Sendable func shrinkString() async {
  await forAll(strings()).id("shrink-string").seed(seed)
    .check { text in try holds(text.unicodeScalars.count < 5) }
}

func counter(_ id: String, _ invariant: String, _ holds: @escaping (Int) -> Bool) async {
  let model = steps { 0 }
    .step("add", integers().atLeast(0).atMost(9)) { total, number in total += number }
    .step("clear") { total in total = 0 }
    .invariant(invariant, holds)
  await forAll(model).id(id).seed(seed).check()
}

/// What a shop took and gave back.
struct Purchase {
  var paid = 0
  var refunded = 0
}

func shop(_ most: Int) async {
  let gold = integers().atLeast(1).atMost(most)
  let model = steps { Purchase() }
    .step("pay", gold) { purchase, paid in
      try assume(purchase.paid + paid <= most * 4)
      purchase.paid += paid
    }
    .step("refund", gold) { purchase, back in
      if back <= purchase.paid - purchase.refunded { purchase.refunded += back }
    }
    .invariant("never refund more than was paid") { shop in shop.refunded <= shop.paid }
  await forAll(model).id("every-state").seed(seed)
    .inEveryState { shop in [shop.paid, shop.refunded] }
    .limit(100_000_000)
    .check()
}
