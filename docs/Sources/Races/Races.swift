// "Races in plain code": a counter and two books written as anyone writes them, over the standard
// library's types, which take ProptasticSync's in their place under the PROPTASTIC condition (on
// for this target, by its settings), so steps on threads can switch inside them.

// snippet: plain-import
#if PROPTASTIC
  import ProptasticSync
#else
  import Synchronization
#endif
// end snippet

// snippet: plain-counter
/// A count that threads share, read and then written, with no lock between.
public final class Counter: Sendable {
  private let count = Atomic<UInt64>(0)

  /// Adds one.
  public func increment() {
    let count = self.count.load(ordering: .sequentiallyConsistent)
    self.count.store(count + 1, ordering: .sequentiallyConsistent)
  }
  // end snippet

  /// A counter at zero.
  public init() {}

  /// The count.
  public var value: UInt64 { count.load(ordering: .sequentiallyConsistent) }
}

/// Counters are alike when their counts are.
extension Counter: Equatable, CustomStringConvertible {
  /// Whether the counts are equal.
  public static func == (one: Counter, other: Counter) -> Bool { one.value == other.value }

  /// `count 2`.
  public var description: String { "count \(value)" }
}

// snippet: plain-transfers
/// Two books, each under its own lock.
public final class Transfers: Sendable {
  private let london = Mutex(0)
  private let newYork = Mutex(0)

  /// Moves one share between the books, locking them in the order given.
  public func moveOne(fromLondon: Bool) {
    if fromLondon {
      move(from: london, to: newYork)
    } else {
      move(from: newYork, to: london)
    }
  }

  private func move(from: borrowing Mutex<Int>, to: borrowing Mutex<Int>) {
    from.withLock { from in
      to.withLock { to in
        from -= 1
        to += 1
      }
    }
  }
  // end snippet

  /// Two books, at nothing.
  public init() {}
}
