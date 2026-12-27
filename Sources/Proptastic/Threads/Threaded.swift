/// The steps a part of a try takes on average: the first steps, and each thread's.
private let average = 2.0

/// The most steps a part takes: the first steps, or a thread.
let longestPart = 5

/// The most threads.
let mostThreads = 8

/// A try's steps on threads, as drawn or pinned: those taken first, on one thread, then each
/// thread's. A run is played on every schedule, each time from the same arguments. A class, so it
/// has no source form of its own: a failure with no interleaving to show pins its seed; and so the
/// first schedule can draw it as it takes the first steps, where the steps draw from what the run
/// has done (decisions 109 and 167).
final class Threaded<S>: CustomStringConvertible {
  private(set) var first: [DrawnStep<S>]
  private(set) var threads: [[DrawnStep<S>]]
  /// The try's source, while the run is still to be drawn, by its first schedule.
  private(set) var lent: Source?

  init(first: [DrawnStep<S>], threads: [[DrawnStep<S>]]) {
    self.first = first
    self.threads = threads
  }

  /// A run on `count` threads to be drawn from `source` by its first schedule, on the state and
  /// the handles its first steps leave as they're taken.
  init(lent source: Source, count: Int) {
    first = []
    threads = Array(repeating: [], count: count)
    lent = source
  }

  /// It, now drawn as `parts`.
  func drawn(_ parts: RunParts<S>) {
    first = parts.parts[0]
    threads = Array(parts.parts.dropFirst())
    lent = nil
  }

  /// How many steps it drew, first and on each thread, as a failure with no interleaving shows
  /// it: `1 first, then 2 and 0 steps`.
  var description: String {
    let counts = threads.map { steps in String(steps.count) }
    return "\(first.count) first, then \(counts.joined(separator: " and ")) steps"
  }
}

/// What drawing one more step of a run on threads did.
enum Drew<S> {
  /// The flag said no more, or the run is as long as it may be.
  case stopped
  /// A step, kept in the part at `part`, 0 for the first steps.
  case kept(DrawnStep<S>, part: Int)
  /// A step drawn and left out: its part was full, or it's a step on a thread whose precondition
  /// didn't hold where it was drawn.
  case left

  /// Whether no more is drawn.
  var stopped: Bool {
    if case .stopped = self { true } else { false }
  }
}

/// A run's parts as they're drawn: the first steps, then each thread's. Each step is drawn with
/// the part it's in before it, 0 for the first steps, else its thread's number (decision 109);
/// each part 2 steps on average and at most 5, a step drawn for a full part not kept. So shrinking
/// deletes steps, simplifies arguments, and moves a step from its thread to before the threads by
/// lowering one choice to 0.
struct RunParts<S> {
  private(set) var parts: [[DrawnStep<S>]]
  /// How likely another step is, each time.
  private let another: Double
  /// How many steps may still be drawn.
  private var left: Int

  /// None drawn yet, of a run on `count` threads.
  init(count: Int) {
    parts = Array(repeating: [], count: count + 1)
    let mean = average * Double(count + 1)
    another = mean / (mean + 1)
    left = longestPart * (count + 1)
  }

  /// The next step of `steps`, drawn from `source`, on `drawing` where the steps draw from what
  /// the run has done: a step whose precondition doesn't hold of that state draws nothing, as its
  /// arguments' domains may rely on it (decision 106), and a domain that can't, as a range past
  /// its bounds, would trap. A first step so drawn is skipped when taken; a step on a thread isn't
  /// placed on its thread at all, its flag, part and pick still read, so no column or pin shows a
  /// step that was never drawn whole (decision 109, as proptastic#411 has it).
  mutating func drawn(_ steps: Steps<S>, from source: Source, on drawing: StepDrawing<S>?)
    -> Drew<S>
  {
    let flag = source.mark
    guard left > 0, source.flag(another) else { return .stopped }
    left -= 1
    let step = source.open(.step, from: flag)
    defer { source.close(step) }
    let part = Int(source.choice(UInt64(parts.count - 1)))
    let pick = source.step(of: steps.kinds.count)
    let kind = steps.kinds[pick]
    let skipped = drawing.map { drawing in !kind.allows(drawing.state) } == true
    guard !skipped || part == 0 else { return .left }
    let drawn = skipped ? steps.skipped(pick) : kind.drawn(from: source, drawing)
    guard parts[part].count < longestPart else { return .left }
    parts[part].append(drawn)
    return .kept(drawn, part: part)
  }
}

/// The runs a try draws where no step draws from what the run has done: all at once, ahead of the
/// first schedule.
struct ThreadsDomain<S>: Domain {
  let steps: Steps<S>
  let count: Int

  func draw(_ source: Source) -> Threaded<S> {
    let span = source.open(.steps)
    defer { source.close(span) }
    source.startSwarm()
    var parts = RunParts<S>(count: count)
    while true {
      if case .stopped = parts.drawn(steps, from: source, on: nil) { break }
    }
    return Threaded(first: parts.parts[0], threads: Array(parts.parts.dropFirst()))
  }
}

/// Steps pinned for one part of a run on threads, made by `thread(…)` or `first(…)`.
public struct Part {
  let first: Bool
  let steps: [Step]
}

/// One thread's steps, in order, for `.example(…)` on steps run on threads, a `thread(…)` for each
/// thread: `thread([step("withdraw", 60 as Int64)])`, as a failure's `pin it:` line gives them.
///
/// ```swift
/// final class Account: @unchecked Sendable {
///   let lock = Proptastic.lock("account")
///   var balance: Int64
///
///   init(_ balance: Int64) { self.balance = balance }
///
///   func deposit(_ amount: Int64) {
///     lock.withLock { _ in balance += amount }
///   }
///
///   func withdraw(_ amount: Int64) -> Bool {
///     lock.withLock { _ in
///       guard balance >= amount else { return false }
///       balance -= amount
///       return true
///     }
///   }
/// }
///
/// let amounts = integers(Int64.self).atLeast(1).atMost(100)
/// let account = steps { Account(100) }
///   .step("withdraw", amounts) { account, amount in record(account.withdraw(amount)) }
///   .invariant("never overdrawn") { account in account.balance >= 0 }
/// await forAll(account).threads(2)
///   .example(thread([step("withdraw", 60 as Int64)]), thread([step("withdraw", 60 as Int64)]))
///   .tries(0)
///   .check()
/// ```
public func thread(_ steps: [Step]) -> Part {
  Part(first: false, steps: steps)
}

/// The steps taken on one thread before the threads start, for `.example(…)` on steps run on
/// threads, before the `thread(…)`s: `first([step("deposit", 100 as Int64)])`.
///
/// ```swift
/// final class Account: @unchecked Sendable {
///   let lock = Proptastic.lock("account")
///   var balance: Int64
///
///   init(_ balance: Int64) { self.balance = balance }
///
///   func deposit(_ amount: Int64) {
///     lock.withLock { _ in balance += amount }
///   }
///
///   func withdraw(_ amount: Int64) -> Bool {
///     lock.withLock { _ in
///       guard balance >= amount else { return false }
///       balance -= amount
///       return true
///     }
///   }
/// }
///
/// let amounts = integers(Int64.self).atLeast(1).atMost(100)
/// let account = steps { Account(0) }
///   .step("deposit", amounts) { account, amount in account.deposit(amount) }
///   .step("withdraw", amounts) { account, amount in record(account.withdraw(amount)) }
///   .invariant("never overdrawn") { account in account.balance >= 0 }
/// let deposit = first([step("deposit", 100 as Int64)])
/// let withdrawal = thread([step("withdraw", 60 as Int64)])
/// await forAll(account).threads(2).example(deposit, withdrawal, withdrawal).tries(0).check()
/// ```
public func first(_ steps: [Step]) -> Part {
  Part(first: true, steps: steps)
}

extension Steps {
  /// The run `.example(…)` pins on `count` threads: perhaps a `first(…)`, then a `thread(…)` for
  /// each thread.
  func pinned(_ parts: [Part], on count: Int) throws(Refused) -> Threaded<S> {
    let first = parts.first?.first == true ? parts[0] : nil
    let threads = parts.dropFirst(first == nil ? 0 : 1)
    guard threads.allSatisfy({ part in !part.first }) else {
      throw Refused(reason: "proptastic: first([…]) goes before the thread([…])s, once")
    }
    guard threads.count == count else {
      throw Refused(
        reason: """
          proptastic: an example of steps on \(counted(count, "thread", "threads")) is \(count) \
          thread([…])s: \(threads.count) given
          """)
    }
    return Threaded(
      first: try pinned(first?.steps ?? []).steps,
      threads: try threads.map { part throws(Refused) in try pinned(part.steps).steps })
  }
}

extension Threaded {
  /// The step `call` took.
  func step(_ call: Call) -> DrawnStep<S> {
    (call.thread == Call.first ? first : threads[call.thread])[call.number - 1]
  }
}
