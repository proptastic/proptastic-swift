/// Says what the step running on a thread saw, `record(account.withdraw(60))`: on threads, some
/// order of the steps, taken one at a time, must give every step what it recorded, or the run
/// fails, `no order of the threads' steps, one at a time, gives what they saw` (decision 39). The
/// last a step records is what it saw. Anywhere else it does nothing.
///
/// ```swift
/// final class Account: @unchecked Sendable {
///   let lock = Proptastic.lock("account")
///   var balance = 100
///
///   func withdraw(_ amount: Int) -> Bool {
///     lock.withLock { _ in
///       guard balance >= amount else { return false }
///       balance -= amount
///       return true
///     }
///   }
/// }
///
/// let withdrawals = steps { Account() }
///   .step("withdraw", integers(Int.self).atLeast(1).atMost(100)) { account, amount in
///     record(account.withdraw(amount))
///   }
///   .invariant("never overdrawn") { account in account.balance >= 0 }
/// await forAll(withdrawals).threads(2).check()
/// ```
public func record<T: Equatable & Sendable>(_ value: T) {
  Recording.slot?.answer = Answer(value)
}

/// Where a step on threads records what it saw, while it runs.
enum Recording {
  /// The slot of the step running on this task, nil outside one.
  @TaskLocal static var slot: AnswerSlot?
}

/// What a step recorded last. Only the step's own thread writes it, before the schedule hears how
/// the step went.
final class AnswerSlot: @unchecked Sendable {
  var answer: Answer?
}

/// A value a step recorded: compared with another by its type's equality, and shown as a failure
/// shows a value, `true`, `"alice"`.
struct Answer: Equatable, Sendable {
  let value: any Equatable & Sendable
  let shown: String

  init<T: Equatable & Sendable>(_ value: T) {
    self.value = value
    shown = Proptastic.shown(value).flat
  }

  static func == (one: Answer, other: Answer) -> Bool {
    same(one.value, other.value)
  }
}

/// Whether `other` is a `T` equal to `one`.
private func same<T: Equatable>(_ one: T, _ other: any Equatable) -> Bool {
  (other as? T) == one
}
