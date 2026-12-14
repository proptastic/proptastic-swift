/// The steps a part of a try takes on average: the first steps, and each thread's.
private let average = 2.0

/// The most steps a part takes: the first steps, or a thread.
let longestPart = 5

/// The most threads.
let mostThreads = 8

/// A try's steps on threads, as drawn or pinned: those taken first, on one thread, then each
/// thread's. A run is played on every schedule, each time from the same arguments. A class, so it
/// has no source form of its own: a failure with no interleaving to show pins its seed.
final class Threaded<S>: CustomStringConvertible {
  let first: [DrawnStep<S>]
  let threads: [[DrawnStep<S>]]

  init(first: [DrawnStep<S>], threads: [[DrawnStep<S>]]) {
    self.first = first
    self.threads = threads
  }

  /// How many steps it drew, first and on each thread, as a failure with no interleaving shows
  /// it: `1 first, then 2 and 0 steps`.
  var description: String {
    let counts = threads.map { steps in String(steps.count) }
    return "\(first.count) first, then \(counts.joined(separator: " and ")) steps"
  }
}

/// The runs a try draws: steps one after another, as a stateful run's are, each with the part
/// it's in drawn before it, 0 for the first steps, else its thread's number (decision 109); each
/// part 2 steps on average and at most 5, a step drawn for a full part not kept. So shrinking
/// deletes steps, simplifies arguments, and moves a step from its thread to before the threads by
/// lowering one choice to 0.
struct ThreadsDomain<S>: Domain {
  let steps: Steps<S>
  let count: Int

  func draw(_ source: Source) -> Threaded<S> {
    let span = source.open(.steps)
    defer { source.close(span) }
    var parts = Array(repeating: [DrawnStep<S>](), count: count + 1)
    let mean = average * Double(count + 1)
    for _ in 0..<(longestPart * (count + 1)) {
      let flag = source.mark
      guard source.flag(mean / (mean + 1)) else { break }
      let step = source.open(.step, from: flag)
      let part = Int(source.choice(UInt64(count)))
      let pick = Int(source.choice(UInt64(steps.kinds.count - 1)))
      let drawn = steps.kinds[pick].draw(source, nil)
      source.close(step)
      if parts[part].count < longestPart { parts[part].append(drawn) }
    }
    return Threaded(first: parts[0], threads: Array(parts.dropFirst()))
  }
}

/// Steps pinned for one part of a run on threads, made by `thread(…)` or `first(…)`.
public struct Part {
  let first: Bool
  let steps: [Step]
}

/// One thread's steps, in order, for `.example(…)` on steps run on threads, a `thread(…)` for each
/// thread: `thread([step("withdraw", 60 as Int64)])`, as a failure's `pin it:` line gives them.
public func thread(_ steps: [Step]) -> Part {
  Part(first: false, steps: steps)
}

/// The steps taken on one thread before the threads start, for `.example(…)` on steps run on
/// threads, before the `thread(…)`s: `first([step("deposit", 100 as Int64)])` (decision 109).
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
