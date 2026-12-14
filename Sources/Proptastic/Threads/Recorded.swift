/// Says what the step running on a thread saw, `record(account.withdraw(60))`: on threads, some
/// order of the steps, taken one at a time, must give every step what it recorded, or the run
/// fails, `no order of the threads' steps, one at a time, gives what they saw` (decision 39). The
/// last a step records is what it saw. Anywhere else it does nothing.
///
/// ```swift
/// .step("withdraw", amounts()) { account, amount in record(account.withdraw(amount)) }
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
