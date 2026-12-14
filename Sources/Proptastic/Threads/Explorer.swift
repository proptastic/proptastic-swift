/// What a schedule that took another path at a point than the same picks did before says: the
/// steps decide by something besides their state and arguments.
let differently = """
  the steps ran differently on the same schedule: they must decide the same way each time, by \
  their state and arguments alone, not by time or by threads of their own
  """

/// Every schedule with at most a bound of preemptions, one after another, depth first, as the
/// picks made at its points: the next changes the last pick that has another option within the
/// bound. A preemption is going on with another thread when the running one could have gone on;
/// when it's done or waiting, any thread may go on for free. Most concurrency bugs need two
/// preemptions or fewer (CHESS's iterative context bounding, Musuvathi and Qadeer, 2007).
struct Explorer: Equatable, Sendable {
  /// A point's pick: which option, of how many, and whether any but the first preempts.
  private struct Pick: Equatable, Sendable {
    var chosen: Int
    let options: Int
    let preempts: Bool
  }

  private let bound: Int
  private var path: [Pick] = []
  private var at = 0

  /// The schedules with at most `bound` preemptions, starting with the first.
  init(bound: Int) {
    self.bound = bound
  }

  /// Which of `options` threads goes on, from 0; the first is the one that was running when
  /// `preempts`, so any other is a preemption. Nil when this point has another number of options
  /// than the same picks met before.
  mutating func pick(_ options: Int, preempts: Bool) -> Int? {
    defer { at += 1 }
    guard at < path.count else {
      path.append(Pick(chosen: 0, options: options, preempts: preempts))
      return 0
    }
    return path[at].options == options ? path[at].chosen : nil
  }

  /// How many points the schedule now begun replays the picks of: up to the one whose pick it
  /// changed.
  var depth: Int { path.count }

  /// Moves to the next schedule: whether there's one within the bound.
  mutating func next() -> Bool {
    at = 0
    for index in path.indices.reversed() {
      let pick = path[index]
      let cost = pick.preempts ? 1 : 0
      if pick.chosen + 1 < pick.options && preemptions(before: index) + cost <= bound {
        path[index].chosen += 1
        path.removeSubrange((index + 1)...)
        return true
      }
    }
    return false
  }

  /// The preemptions the picks before `end` make.
  private func preemptions(before end: Int) -> Int {
    path[..<end].filter { pick in pick.preempts && pick.chosen > 0 }.count
  }
}
