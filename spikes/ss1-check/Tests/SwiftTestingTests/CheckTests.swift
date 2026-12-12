import Foundation
import Spike
import Testing

struct Unsorted: Error {}

// Each fails on a list holding a value of 10 or more, which shrinks to [10].

@Test func expectA() async {
  let outcome = await checkA { xs in #expect(xs.allSatisfy { $0 < 10 }) }
  print("SS1 expectA", outcome)
}

@Test func throwA() async {
  let outcome = await checkA { xs in if xs.contains(where: { $0 >= 10 }) { throw Unsorted() } }
  print("SS1 throwA", outcome)
}

@Test func requireA() async {
  let outcome = await checkA { xs in try #require(xs.allSatisfy { $0 < 10 }) }
  print("SS1 requireA", outcome)
}

@Test func expectB() {
  let outcome = checkB { xs in #expect(xs.allSatisfy { $0 < 10 }) }
  print("SS1 expectB", outcome)
}

@Test func expectC() async {
  let outcome = await checkC { xs in #expect(xs.allSatisfy { $0 < 10 }) }
  print("SS1 expectC", outcome)
}

@Test func passingA() async {
  let outcome = await checkA { xs in #expect(xs.count < 100) }
  print("SS1 passingA", outcome)
}

@Suite struct Identity {
  @Test func plain() { print("SS1 identity plain", identity()) }
  @Test("A display name") func named() { print("SS1 identity named", identity()) }
  @Test(arguments: [1, 2]) func parameterised(value: Int) {
    print("SS1 identity parameterised \(value)", identity())
  }
  @Test(arguments: [3]) func labelled(amount value: Int) {
    print("SS1 identity labelled", identity())
  }
  @Test func detached() async {
    let inside = await Task.detached { identity() }.value
    print("SS1 identity detached", inside)
  }
  @Test func thread() {
    final class Seen: @unchecked Sendable { var text = "" }
    let seen = Seen()
    let done = DispatchSemaphore(value: 0)
    Thread { seen.text = identity(); done.signal() }.start()
    done.wait()
    print("SS1 identity thread", seen.text)
  }
  @Suite struct Nested {
    @Test func deeper() { print("SS1 identity nested", identity()) }
  }
}

@Test func colour() { print("SS1 terminal", terminal()) }

