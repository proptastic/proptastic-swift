import Foundation
import Synchronization

#if canImport(Glibc)
  import Glibc
#elseif canImport(Android)
  import Android
#elseif canImport(Darwin)
  import Darwin
#endif

extension Search {
  /// The input an armed search is running, and since when, so one that hangs is named (decision
  /// 70). A check that never returns would hold the search for ever, with nothing said of the input
  /// that did it, so a thread beside the search looks at the time: an input that has run past its
  /// limit is written, its choices, to `fuzz/hang-<hash>` in proptastic's directory, and the
  /// process ends with 3, which `fuzz` reads.
  ///
  /// The input is timed while it's drawn and while its check runs, but not during a schedule of
  /// steps on threads or tasks, which has a deadline of its own, 10 seconds, and fails as stuck,
  /// saying more than a hang does (`untimed`).
  ///
  /// The thread looks at the time first and copies the input only once it's late, so a search
  /// pays for a few looks at the clock an input, not for a copy of each.
  final class Watched: Sendable {
    /// How long an input may run unless `PROPTASTIC_FUZZ_INPUT_LIMIT` says otherwise: a second,
    /// as the Java edition's worker gives one.
    static let limit = Duration.seconds(1)

    /// What the process ends with when an input hangs, as a worker does.
    static let hung: Int32 = 3

    /// What the process's one armed search runs; nothing, until it's armed.
    static let process = Watched()

    private let running = Mutex(Timing())

    /// The search runs `input` from `now`.
    func starts(_ input: Held, at now: ContinuousClock.Instant = .now) {
      running.withLock { $0 = Timing(input: input, since: now) }
    }

    /// Times the input from now, or not at all until it's told to again: whether it was timed.
    @discardableResult func timed(_ timed: Bool) -> Bool {
      let since = timed ? ContinuousClock.now : nil
      return running.withLock { running in
        defer { running.since = since }
        return running.since != nil
      }
    }

    /// Runs `run`, which has a deadline of its own, with the input untimed, then timed again from
    /// its end if it was before: a schedule run to shrink a find isn't.
    func untimed(_ run: () -> Void) {
      let before = timed(false)
      run()
      if before { timed(true) }
    }

    /// The choices of the input that has run for `limit` or longer by `now`, if one has.
    func overdue(_ limit: Duration, at now: ContinuousClock.Instant = .now) -> Choices? {
      running.withLock { running in
        guard let since = running.since, now - since >= limit else { return nil }
        return running.input?.choices
      }
    }

    /// Watches on a thread of its own, looking ten times in each `limit`: the first input past it
    /// is written in `dir`, proptastic's directory, and ends the process.
    func watch(in dir: URL, limit: Duration, by outside: Outside = Outside()) {
      let look = max(seconds(limit) / 10, 0.01)
      let watching = Thread { [self] in
        while true {
          outside.pause(look)
          guard let choices = overdue(limit) else { continue }
          do { try FuzzArea.writeHang(choices, in: dir) } catch {
            let said =
              "proptastic: an input ran past its limit, and couldn't be written: \(error)\n"
            try? outside.errors.write(contentsOf: Data(said.utf8))
          }
          outside.end(Self.hung)
        }
      }
      watching.name = "proptastic-fuzz-watchdog"
      watching.start()
    }
  }

  /// How the watch waits, says what went wrong and ends the process: as a process does, or as a
  /// test has it.
  struct Outside: Sendable {
    var pause: @Sendable (TimeInterval) -> Void = Thread.sleep(forTimeInterval:)
    var errors = FileHandle.standardError
    /// Not `exit`, whose handlers would run beside the check that's still going.
    var end: @Sendable (Int32) -> Never = _exit
  }

  /// The input a search runs, as another thread can read it: a `Source` is its own thread's.
  enum Held: Sendable {
    /// The choices it's drawn from: replayed, they draw it again.
    case choices(Choices)
    /// What it has drawn so far, for one drawn afresh.
    case noted(Noted)

    var choices: Choices {
      switch self {
      case .choices(let choices): choices
      case .noted(let noted): noted.choices
      }
    }
  }

  /// The choices a fresh input has drawn so far, noted as it draws them.
  final class Noted: Sendable {
    private let drawn = Mutex<[Choice]>([])

    func add(_ choice: Choice) {
      drawn.withLock { $0.append(choice) }
    }

    var choices: Choices { Choices(drawn.withLock { $0 }) }
  }
}

/// What `Search.Watched` holds: the input that runs, and since when, while it's timed.
private struct Timing {
  var input: Search.Held?
  var since: ContinuousClock.Instant?
}
