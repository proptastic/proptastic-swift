import Spike
import Testing

/// Traps on a list holding a value of 10 or more: an index out of range.
@Test func crashing() {
  let outcome = check { xs in
    let table = Array(repeating: 0, count: 10)
    for x in xs { _ = table[x] }
  }
  print("SS2 crashing", outcome)
}

/// Passes: what the in-flight writes cost a try.
@Test func passing() {
  let outcome = check { xs in _ = xs.count }
  print("SS2 passing", outcome)
}

/// Runs beside `crashing` in the same process, to see what a crash elsewhere does to it.
@Test func neighbour() async throws {
  try await Task.sleep(nanoseconds: 50_000_000)
  print("SS2 neighbour finished")
}

@Test func argv() { print("SS2 argv", arguments()) }
