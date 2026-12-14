import Synchronization

/// What `ProptasticSync`'s types call so that steps on threads can switch inside the code under
/// test (decisions 39 and 65, E22): Swift has no agent to rewrite code, so the code imports
/// `ProptasticSync` in place of `Synchronization` under `#if PROPTASTIC`, and each of its types
/// calls the schedule here before what it does. proptastic's steps on threads give it; nothing
/// else does.
///
/// Off a schedule there are none, and each type does the plain thing at its plain cost: one look
/// at a task-local. On one, a call is a point where another thread may go on, and a lock another
/// thread holds makes this one wait while another runs.
@_spi(Points)
public protocol Points: Sendable {
  /// Whether the calling thread is the one these points are for: a task the code under test
  /// starts in a step copies its task-locals, but runs elsewhere, outside the schedule.
  var here: Bool { get }

  /// A point before what `at` says, `stores at Bank/Counter.swift:12`, which a preemption there
  /// names, `paused before it stores at Bank/Counter.swift:12`.
  func point(_ at: String)

  /// Takes `lock`, a point first, waiting while another thread holds it: `held`, or `over` once
  /// the schedule is.
  func lock(_ lock: LockName) -> Taken

  /// Tries to take `lock`, a point first: `held` when it was free and now is, `busy` when another
  /// thread holds it, or `over` once the schedule is.
  func tryLock(_ lock: LockName) -> Taken

  /// Lets `lock` go, so a thread waiting for it can go on: whether this thread held it on the
  /// schedule, and so took the caller's own lock too.
  func unlock(_ lock: LockName) -> Bool
}

/// Where the code under test finds the points of the schedule its thread takes steps on.
@_spi(Points)
public enum Scheduling {
  /// The points of the schedule whose steps this task takes, as proptastic sets them.
  @TaskLocal public static var points: (any Points)?

  /// The points of the schedule the calling thread takes steps on: none off one.
  static var current: (any Points)? {
    guard let points, points.here else { return nil }
    return points
  }
}

/// How a lock asked of a schedule went.
@_spi(Points)
public enum Taken: Sendable, Equatable {
  /// The schedule gave it: the caller takes its own lock too, for code outside the schedule.
  case held
  /// Another thread holds it: a try fails.
  case busy
  /// The schedule is over, and its threads finish their steps one at a time, every lock theirs:
  /// the caller goes on without its own, which a thread left waiting may hold.
  case over
}

/// The last serial given a lock.
private let serials = Atomic<UInt64>(0)

/// A lock as a schedule knows it: a serial, its own, and what it's called.
@_spi(Points)
public final class LockName: Sendable {
  /// Its own: no other lock made in the process has it.
  public let serial: UInt64
  /// What it's called.
  public let called: Called

  /// What a lock is called.
  public enum Called: Sendable, Equatable {
    /// Given to `lock(name)`: `account`.
    case given(String)
    /// Made by a type's `init` at `fileID:line`: `Mutex made at Bank/Account.swift:9`.
    case made(String, fileID: String, line: Int)
  }

  /// A lock called as `called` says.
  public init(_ called: Called) {
    serial = serials.add(1, ordering: .relaxed).newValue
    self.called = called
  }
}
