// "Finding a deadlock": two books, London and New York, each under its own lock, and a desk that
// moves shares between them holding both. The inherited desk takes the locks in the order it's
// given them, so two moves the opposite way deadlock; the fix takes them in one order, by name.
// Each book takes its lock from the test, so the test can name it.
import ProptasticSync
import Synchronization

/// One office's book: a position in one stock, and its limit, guarded by a lock.
public final class Book: Sendable {
  /// The book's name.
  public let name: String
  /// The most it may hold.
  public let limit: Int
  private let lock: ProptasticSync.Mutex<Void>
  private let held: Synchronization.Atomic<Int>

  /// A book named `name` at `position`, which may not pass `limit`, under a lock of its own.
  public convenience init(_ name: String, position: Int, limit: Int) {
    self.init(name, position: position, limit: limit, lock: ProptasticSync.Mutex(()))
  }

  /// A book as `init(_:position:limit:)` opens it, guarded by `lock`: the seam a test names it by.
  public init(
    _ name: String, position: Int, limit: Int, lock: consuming ProptasticSync.Mutex<Void>
  ) {
    (self.name, self.limit) = (name, limit)
    self.lock = lock
    held = Synchronization.Atomic(position)
  }

  /// What it holds.
  public var position: Int { held.load(ordering: .sequentiallyConsistent) }

  // snippet: deadlock-book
  /// Runs `work` holding this book's lock, waiting for it if need be.
  public func whileLocked(_ work: () -> Void) {
    lock.withLock { _ in work() }
  }

  /// Moves `quantity` to `other`, if it fits within its limit.
  public func give(to other: Book, _ quantity: Int) {
    if other.position + quantity <= other.limit {
      held.subtract(quantity, ordering: .sequentiallyConsistent)
      other.held.add(quantity, ordering: .sequentiallyConsistent)
    }
  }
  // end snippet
}

/// What moves shares between books: `TransferDesk`, or `OrderedTransferDesk`, the fix.
public protocol Transfers: Sendable {
  /// Moves `quantity` from one book to the other, holding both.
  func move(_ from: Book, _ to: Book, _ quantity: Int)
}

// snippet: deadlock-desk
/// The desk as inherited: it locks the book it moves from, then the one
/// it moves to.
public struct TransferDesk: Transfers {
  /// A desk, as the code opens one.
  public init() {}

  /// Moves `quantity` from one book to the other, holding both.
  public func move(_ from: Book, _ to: Book, _ quantity: Int) {
    from.whileLocked { to.whileLocked { from.give(to: to, quantity) } }
  }
}
// end snippet

// snippet: deadlock-fix
/// The fix: whichever way a move goes, the book whose name comes first is
/// locked first.
public struct OrderedTransferDesk: Transfers {
  /// A desk, as the code opens one.
  public init() {}

  /// Moves `quantity` from one book to the other, holding both, and
  /// always locking the book whose name comes first first.
  public func move(_ from: Book, _ to: Book, _ quantity: Int) {
    let (first, second) = from.name < to.name ? (from, to) : (to, from)
    first.whileLocked { second.whileLocked { from.give(to: to, quantity) } }
  }
}
// end snippet
