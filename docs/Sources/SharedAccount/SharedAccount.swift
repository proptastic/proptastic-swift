// "Concurrency": an account threads share. Every read and write of the balance holds the lock,
// yet a withdrawal checks, lets go, then takes. It takes its lock from the test, so the test can
// name it; code of your own would import ProptasticSync under a flag, as "Races in plain code"
// says.
import ProptasticSync
import Synchronization

/// An account the threads share: `SharedAccount`, or `HeldAccount`, the fix.
public protocol Account: AnyObject, Sendable {
  func deposit(_ amount: Int)
  func withdraw(_ amount: Int) -> Bool
  var balance: Int { get }
}

/// An account guarded by one lock, its balance in cents, read and written under the lock.
public final class SharedAccount: Account {
  private let lock: ProptasticSync.Mutex<Void>
  private let cents: Synchronization.Atomic<Int>

  /// An account opened with `balance`, guarded by `lock`.
  public init(_ balance: Int, lock: consuming ProptasticSync.Mutex<Void>) {
    self.lock = lock
    cents = Synchronization.Atomic(balance)
  }

  // snippet: concurrency-account
  /// Takes `amount` if the balance covers it, and says whether it did.
  public func withdraw(_ amount: Int) -> Bool {
    if !covers(amount) {
      return false
    }
    take(amount)
    return true
  }

  private func covers(_ amount: Int) -> Bool {
    lock.withLock { _ in cents.load(ordering: .sequentiallyConsistent) >= amount }
  }

  private func take(_ amount: Int) {
    lock.withLock { _ in
      _ = cents.subtract(amount, ordering: .sequentiallyConsistent)
    }
  }
  // end snippet

  /// Adds `amount`.
  public func deposit(_ amount: Int) {
    lock.withLock { _ in _ = cents.add(amount, ordering: .sequentiallyConsistent) }
  }

  /// The balance.
  public var balance: Int {
    lock.withLock { _ in cents.load(ordering: .sequentiallyConsistent) }
  }
}

/// The fix: a withdrawal holds the lock from the check to the take.
public final class HeldAccount: Account {
  private let lock: ProptasticSync.Mutex<Void>
  private let cents: Synchronization.Atomic<Int>

  /// An account opened with `balance`, guarded by `lock`.
  public init(_ balance: Int, lock: consuming ProptasticSync.Mutex<Void>) {
    self.lock = lock
    cents = Synchronization.Atomic(balance)
  }

  /// Adds `amount`.
  public func deposit(_ amount: Int) {
    lock.withLock { _ in _ = cents.add(amount, ordering: .sequentiallyConsistent) }
  }

  // snippet: concurrency-fix
  /// Takes `amount` if the balance covers it, holding the lock from the
  /// check to the take.
  public func withdraw(_ amount: Int) -> Bool {
    lock.withLock { _ in
      if cents.load(ordering: .sequentiallyConsistent) < amount {
        return false
      }
      _ = cents.subtract(amount, ordering: .sequentiallyConsistent)
      return true
    }
  }
  // end snippet

  /// The balance.
  public var balance: Int {
    lock.withLock { _ in cents.load(ordering: .sequentiallyConsistent) }
  }
}

/// An account that never checks: a withdrawal is always paid.
public final class TrustingAccount: Account {
  private let lock: ProptasticSync.Mutex<Void>
  private let cents: Synchronization.Atomic<Int>

  /// An account opened with `balance`, guarded by `lock`.
  public init(_ balance: Int, lock: consuming ProptasticSync.Mutex<Void>) {
    self.lock = lock
    cents = Synchronization.Atomic(balance)
  }

  /// Adds `amount`.
  public func deposit(_ amount: Int) {
    lock.withLock { _ in _ = cents.add(amount, ordering: .sequentiallyConsistent) }
  }

  // snippet: concurrency-trusting
  /// Takes `amount`, and says it did.
  public func withdraw(_ amount: Int) -> Bool {
    lock.withLock { _ in
      _ = cents.subtract(amount, ordering: .sequentiallyConsistent)
      return true
    }
  }
  // end snippet

  /// The balance.
  public var balance: Int {
    lock.withLock { _ in cents.load(ordering: .sequentiallyConsistent) }
  }
}
