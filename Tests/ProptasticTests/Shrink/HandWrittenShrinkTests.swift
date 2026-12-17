import Testing

@testable import Proptastic

/// Whether items, each a flag and a value, sum to 3,000 or more.
func sumsTo3000(_ values: [UInt64]) -> Bool {
  let items = stride(from: 0, to: values.count, by: 2).map {
    Array(values[$0..<min($0 + 2, values.count)])
  }
  let flagged = items.allSatisfy { item in item[0] == 1 || item.count == 1 }
  return flagged && stride(from: 1, to: values.count, by: 2).map { values[$0] }.reduce(0, +) >= 3000
}

/// Whether ten values are all alike.
func tenAlike(_ values: [UInt64]) -> Bool { values.count == 10 && Set(values).count == 1 }

/// Whether `values` is a flag and two values summing to 800, or one value of 800 or more alone.
func gathered(_ values: [UInt64]) -> Bool {
  values.count == 3 && values[0] == 1
    ? values[1] + values[2] >= 800 : values.count == 1 && values[0] >= 800
}

/// A flag, then two values of 400 under `bound`.
func flagAndTwo(_ bound: UInt64) -> [Choice] { under(1, [1]) + under(bound, [400, 400]) }

/// `count` items of `value`, each its flag and its value up to 1,000, then the flag that ends them.
func evenItems(_ value: UInt64, _ count: Int) -> [Choice] {
  Array(repeating: under(1, [1]) + under(1000, [value]), count: count).flatMap { $0 }
    + under(1, [0])
}

/// Ten flags, then a digit that fails from 5 up, as one element's span.
func tenFlagsThen(_ digit: UInt64) -> Typed {
  spanned(.element, 10, under(1, [UInt64](repeating: 1, count: 10)) + under(9, [digit]))
}

/// Whether the last of one or eleven values is 5 or more.
func lastFromFive(_ values: [UInt64]) -> Bool {
  [1, 11].contains(values.count) && values[values.count - 1] >= 5
}

/// Whether 300 or 296 fails with a second value of 5 or more, or 292 with any or none.
func steppedDown(_ values: [UInt64]) -> Bool {
  switch values.first {
  case 300, 296: return values.count == 2 && values[1] >= 5
  case 292: return values.count <= 2
  default: return false
  }
}

/// Items of 700 and 900 in turn, each with its flag, eight of them, then the end's flag.
let sevensAndNines =
  Array(
    repeating: under(1, [1]) + under(1000, [700]) + under(1, [1]) + under(1000, [900]), count: 4
  ).flatMap { $0 } + under(1, [0])

/// Shrinks of choices written by hand, between them reaching each pass.
func handWritten() -> [(Typed, ([UInt64]) -> Bool)] {
  [
    (tenFlagsThen(9), lastFromFive),
    (spanned(.record, 10, under(9, [UInt64](repeating: 3, count: 10))), tenAlike),
    (bare(under(9, [UInt64](repeating: 3, count: 10))), tenAlike),
    (bare(sevensAndNines), sumsTo3000),
    (bare(under(1000, [300, 9])), steppedDown),
    (bare(under(1000, [1000])), { $0.count == 1 && [62, 1000].contains($0[0]) }),
    (bare(under(.max, [1, 0])), { $0 == [1, 0] || $0 == [0, .max - 2] }),
    (bare(under(.max, [0, 0, 9])), { $0.count == 3 && $0[2] >= 4 }),
    (tenFlagsThen(5), lastFromFive),
  ]
}

/// More, where one pass alone makes progress in a round.
func moreHandWritten() -> [(Typed, ([UInt64]) -> Bool)] {
  [
    (bare(under(9, [3, 3])), { $0.count == 2 && $0[0] == $0[1] }),
    (bare(evenItems(600, 5)), sumsTo3000),
    (bare(under(.max, [UInt64](repeating: 1, count: 9))), { $0.count == 9 && Set($0).count == 1 }),
    (bare(under(.max, [0, 0])), { $0.count == 2 }),
    (bare(flagAndTwo(1000)), gathered),
    (bare(flagAndTwo(UInt64(Int64.max))), gathered),
    (bare(under(0, [0]) + under(1000, [400, 400])), { $0.count == 3 && $0[1] + $0[2] >= 800 }),
    (bare(under(9, [4, 4])), { $0.count == 2 && $0[0] == $0[1] && $0[0] >= 1 }),
    (
      bare(under(9, [5, 3, 5, 3])),
      { $0.count == 4 && $0[0] == $0[2] && $0[0] >= 2 && $0[1] + $0[3] >= 1 }
    ),
  ]
}

/// What the shrinks of choices written by hand come to, as the Rust edition's do.
let handWrittenTraces = [
  "25 3 5/9 17761144470973664543",
  "70 1 0/9 0/9 0/9 0/9 0/9 0/9 0/9 0/9 0/9 0/9 13083158993146931770",
  "215 0 3/9 3/9 3/9 3/9 3/9 3/9 3/9 3/9 3/9 3/9 3127203698678251269",
  "483 9 1/1 1000/1000 1/1 1000/1000 1/1 1000/1000 17534913620855577790",
  "208 9 292/1000 1641737162420931688",
  "76 1 62/1000 5845430148933395383",
  "259 1 0/18446744073709551615 18446744073709551613/18446744073709551615 6408645641478477225",
  "12 1 0/18446744073709551615 0/18446744073709551615 4/18446744073709551615 4339162623980739722",
  "23 1 5/9 12251362258152580070",
  "4 1 0/9 0/9 5717854223069443145",
  "363 3 1/1 1000/1000 1/1 1000/1000 1/1 1000/1000 13596745722760830601",
  "89 1 " + Array(repeating: "0/18446744073709551615", count: 9).joined(separator: " ")
    + " 13424671376040632085",
  "2 0 0/18446744073709551615 0/18446744073709551615 6943236618172956460",
  "89 1 800/1000 12005145224794000798",
  "89 1 800/9223372036854775807 12005145224794000798",
  "127 1 0/0 0/1000 800/1000 8245317782650214878",
  "18 2 1/9 1/9 79136906129337263",
  "67 3 2/9 0/9 2/9 1/9 15449778469655096978",
]

@Suite struct HandWrittenShrinkTests {
  @Test func shrinksOfChoicesWrittenByHandFollowTheirTraces() async {
    var traces: [String] = []
    for (start, fails) in handWritten() + moreHandWritten() {
      traces.append(await tracedBare(start, fails))
    }
    #expect(traces == handWrittenTraces)
  }
}
